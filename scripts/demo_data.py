import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SCENARIOS = Path(__file__).parents[1] / "demo" / "scenarios.json"
SETTLED = {"COMPLETED", "DENIED", "FAILED", "WAITING_APPROVAL", "ESCALATED", "EXPIRED"}
OPERATOR = "erin"
APPROVER = "carol"
PARALLEL = 3


class Api:
    def __init__(self, base: str, people: dict[str, str]) -> None:
        self.base = base.rstrip("/")
        self.people = people

    def call(self, method: str, path: str, user: str, body: object = None) -> tuple[int, object]:
        headers = {"X-User-Id": user, "X-User-Groups": self.people[user], "Content-Type": "application/json"}
        if token := os.environ.get("ANTARA_SERVICE_TOKEN"):
            headers["Authorization"] = f"Bearer {token}"
        data = json.dumps(body).encode() if body is not None else None
        for _ in range(20):
            request = urllib.request.Request(self.base + path, data=data, method=method, headers=headers)
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    return response.status, json.loads(response.read() or b"null")
            except urllib.error.HTTPError as error:
                if error.code != 429:
                    return error.code, error.read().decode()
                time.sleep(float(error.headers.get("Retry-After") or 5))
        return 429, "still busy after 20 tries"

    def ask(self, user: str, text: str, timeout: float = 300) -> dict:
        status, started = self.call("POST", "/agent/runs", user, {"question": text})
        if status != 202:
            return {"status": f"HTTP {status}", "detail": started}
        deadline = time.time() + timeout
        while time.time() < deadline:
            _, state = self.call("GET", f"/agent/runs/{started['run_id']}", user)
            if isinstance(state, dict) and state.get("status") in SETTLED:
                return state
            time.sleep(2)
        return {"status": "TIMEOUT"}


class Tally:
    def __init__(self) -> None:
        self.problems: list[str] = []

    def expect(self, ok: bool, done: str, problem: str) -> None:
        print(f"  {'ok  ' if ok else 'FAIL'} {done if ok else problem}", flush=True)
        if not ok:
            self.problems.append(problem)


def seed_incidents(api: Api, incidents: list[dict], tally: Tally, pool: ThreadPoolExecutor) -> None:
    for group in incidents:
        print(f"incident · {group['system']}", flush=True)
        first_user, first_text = group["reports"][0]
        first = api.ask(first_user, first_text)
        rest = list(pool.map(lambda report: api.ask(*report), group["reports"][1:]))
        ids = {(state.get("incident") or {}).get("incident_id") for state in [first, *rest]}
        incident_id = next(iter(ids))
        tally.expect(
            len(ids) == 1 and incident_id is not None,
            f"{len(group['reports'])} reports merged into one incident",
            f"{group['system']} reports landed in {len(ids)} incidents: {ids}",
        )
        if incident_id is None:
            continue
        for note in group.get("updates", []):
            status, _ = api.call("POST", f"/ops/incidents/{incident_id}/updates", OPERATOR, {"text": note})
            tally.expect(status == 200, "service desk update posted", f"update failed with HTTP {status}")
        if resolution := group.get("resolution"):
            body = {"text": resolution, "resolve": True}
            status, _ = api.call("POST", f"/ops/incidents/{incident_id}/updates", OPERATOR, body)
            tally.expect(status == 200, "resolved", f"resolve failed with HTTP {status}")


def seed_tickets(api: Api, tickets: list[list[str]], tally: Tally) -> None:
    print("tickets", flush=True)
    for user, text in tickets:
        state = api.ask(user, text)
        made = [result for result in state.get("tool_results", []) if result.get("status") == "COMPLETED"]
        answer = (state.get("answer") or "")[:90]
        tally.expect(bool(made), f"{user}: {answer}", f"{user}: no ticket ({state.get('status')})")


def seed_access(api: Api, requests: list[dict], tally: Tally) -> None:
    print("access requests", flush=True)
    for item in requests:
        state = api.ask(item["user"], item["text"])
        if api.people[item["user"]] == "contractors":
            denied = state.get("status") == "DENIED"
            tally.expect(denied, f"{item['user']}: denied by policy", f"{item['user']}: {state.get('status')}")
            continue
        approval = state.get("approval_id")
        tally.expect(bool(approval), f"{item['user']}: waiting for a manager", f"{item['user']}: no approval opened")
        if approval and item.get("decision"):
            body = {"approved": item["decision"] == "approve"}
            status, _ = api.call("POST", f"/approvals/{approval}/decision", APPROVER, body)
            verdict = "approved" if body["approved"] else "denied"
            tally.expect(status == 202, f"{item['user']}: {verdict} by carol", f"decision HTTP {status}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Fill Antara with the demo scenarios through its public API")
    parser.add_argument("--api", default=os.environ.get("ANTARA_URL", "http://localhost:8000"))
    args = parser.parse_args()
    scenarios = json.loads(SCENARIOS.read_text())
    api = Api(args.api, scenarios["people"])
    tally = Tally()
    started = time.time()
    with ThreadPoolExecutor(PARALLEL) as pool:
        seed_incidents(api, scenarios["incidents"], tally, pool)
    seed_tickets(api, scenarios["tickets"], tally)
    seed_access(api, scenarios["access_requests"], tally)
    print(f"\n{len(tally.problems)} problems · {time.time() - started:.0f} s")
    sys.exit(1 if tally.problems else 0)


if __name__ == "__main__":
    main()
