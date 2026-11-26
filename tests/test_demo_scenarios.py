import json
from pathlib import Path

import pytest

from agent.triage import classify_by_rules, incident_system, tools_for
from common.models import Intent

SCENARIOS = json.loads((Path(__file__).parents[1] / "demo" / "scenarios.json").read_text())
INCIDENT_REPORTS = [(group["system"], text) for group in SCENARIOS["incidents"] for _, text in group["reports"]]


@pytest.mark.parametrize(("system", "text"), INCIDENT_REPORTS)
def test_each_outage_report_is_an_incident_for_its_system(system: str, text: str) -> None:
    assert classify_by_rules(text) == Intent.INCIDENT
    assert incident_system(text) == system


@pytest.mark.parametrize(("user", "text"), SCENARIOS["tickets"])
def test_each_ticket_request_offers_only_the_ticket_tool(user: str, text: str) -> None:
    assert classify_by_rules(text) == Intent.ACTION
    assert tools_for(text) == ["create_ticket"]


@pytest.mark.parametrize("request_", SCENARIOS["access_requests"], ids=lambda item: item["user"])
def test_each_access_request_offers_only_the_access_tool(request_: dict[str, str]) -> None:
    assert classify_by_rules(request_["text"]) == Intent.ACTION
    assert tools_for(request_["text"]) == ["request_access"]
    assert request_.get("decision") in {None, "approve", "deny"}


def test_every_person_in_a_scenario_has_groups() -> None:
    people = SCENARIOS["people"]
    named = {user for group in SCENARIOS["incidents"] for user, _ in group["reports"]}
    named |= {user for user, _ in SCENARIOS["tickets"]} | {item["user"] for item in SCENARIOS["access_requests"]}
    assert named <= people.keys()
