#!/usr/bin/env sh
# Scaled-down local stack for UI/UX review: 8 small containers, the 1.5B model on the host's Ollama.
# Usage: scripts/lite.sh up | seed | demo | smoke | ux | down | reset | status | logs [service]
set -e
cd "$(dirname "$0")/.."
COMPOSE="docker compose -p antara-lite -f deploy/compose/docker-compose.yml -f deploy/compose/docker-compose.lite.yml"
URL="http://localhost:8010"
CHAT_MODEL="${LLM_MODEL:-qwen2.5:1.5b}"
EMBED_MODEL="${EMBEDDING_MODEL:-nomic-embed-text}"
SECRETS="deploy/compose/.lite.env"
PASSWORDS="deploy/compose/.lite-passwords"
DEMO_USERS="alice:employees bob:contractors carol:employees,managers dave:employees,security-leads erin:employees,operators sam:employees,service-desk"
command="${1:-}"
[ $# -gt 0 ] && shift

ensure_secrets() {
  [ -f "$SECRETS" ] && return
  python3 - "$SECRETS" "$PASSWORDS" <<'PY'
import json, secrets, sys
sys.path.insert(0, ".")
from common.passwords import hash_password
admin, demo = secrets.token_urlsafe(12), secrets.token_urlsafe(9)
users = {"admin": {"groups": ["admins", "employees"], "password": hash_password(admin)}}
with open(sys.argv[1], "w") as env:
    env.write(f"SESSION_SECRET={secrets.token_urlsafe(32)}\n")
    env.write(f"SERVICE_TOKEN={secrets.token_urlsafe(32)}\n")
    # compose expands $ in env files, so the password hashes need $$
    env.write(f"LOGIN_USERS={json.dumps(users, separators=(',', ':')).replace('$', '$$')}\n")
with open(sys.argv[2], "w") as out:
    out.write(f"ADMIN_PASSWORD={admin}\nDEMO_PASSWORD={demo}\n")
PY
  chmod 600 "$SECRETS" "$PASSWORDS"
}

secret() { sed -n "s/^$1=//p" "$2"; }

create_demo_accounts() {
  jar=$(mktemp)
  curl -fs -c "$jar" -H 'content-type: application/json' -o /dev/null \
    -d "{\"username\":\"admin\",\"password\":\"$(secret ADMIN_PASSWORD "$PASSWORDS")\"}" "$URL/auth/login"
  for entry in $DEMO_USERS; do
    name=${entry%%:*}
    groups=$(echo "${entry#*:}" | sed 's/,/","/g')
    code=$(curl -s -b "$jar" -o /dev/null -w '%{http_code}' -H 'content-type: application/json' \
      -d "{\"username\":\"$name\",\"password\":\"$(secret DEMO_PASSWORD "$PASSWORDS")\",\"groups\":[\"$groups\"]}" \
      "$URL/admin/accounts")
    case "$code" in 201) echo "  account $name created" ;; 409) ;; *) echo "  account $name: HTTP $code" >&2 ;; esac
  done
  rm -f "$jar"
}

export_token() { ANTARA_SERVICE_TOKEN=$(secret SERVICE_TOKEN "$SECRETS"); export ANTARA_SERVICE_TOKEN; }

case "$command" in
  up)
    command -v ollama > /dev/null || { echo "install Ollama first: https://ollama.com" >&2; exit 1; }
    curl -fs http://localhost:11434/api/tags > /dev/null || { echo "start Ollama first (ollama serve)" >&2; exit 1; }
    for model in "$CHAT_MODEL" "$EMBED_MODEL"; do
      ollama list | grep -q "^$model" || ollama pull "$model"
    done
    ensure_secrets
    $COMPOSE "$@" up -d --build
    scripts/migrate.sh lite
    printf 'waiting for the API'
    for _ in $(seq 1 60); do
      curl -fs "$URL/healthz" > /dev/null 2>&1 && break
      printf '.'
      sleep 2
    done
    echo
    create_demo_accounts
    echo "helpdesk  $URL"
    echo "sign in   admin / $(secret ADMIN_PASSWORD "$PASSWORDS")   (Accounts page: create people and assign roles)"
    echo "demo      alice bob carol dave erin sam / $(secret DEMO_PASSWORD "$PASSWORDS")"
    echo "ops       $URL/ops"
    echo "temporal  http://localhost:8243"
    echo "next: scripts/lite.sh seed"
    ;;
  seed)
    export_token
    ANTARA_URL="$URL" scripts/seed.sh
    ;;
  demo)
    $COMPOSE exec -T temporal temporal workflow terminate \
      --query 'ExecutionStatus="Running" AND (WorkflowType="AgentRunWorkflow" OR WorkflowType="AccessLeaseWorkflow")' \
      --reason "demo data reset" --yes > /dev/null 2>&1 || true
    $COMPOSE exec -T app-db psql -q -v ON_ERROR_STOP=1 -U antara < demo/reset.sql
    echo "ended open requests and leases; cleared tickets, approvals, access grants, incidents and the ops event log"
    export_token
    python3 scripts/demo_data.py --api "$URL" "$@"
    ;;
  down)
    $COMPOSE --profile full --profile auth down "$@"
    ;;
  smoke)
    export_token
    python3 scripts/smoke.py --api "$URL" "$@"
    ;;
  ux)
    ANTARA_DEMO_PASSWORD=$(secret DEMO_PASSWORD "$PASSWORDS") ANTARA_ADMIN_PASSWORD=$(secret ADMIN_PASSWORD "$PASSWORDS") \
      python3 -m evals.ux --api "$URL" "$@"
    ;;
  reset)
    $COMPOSE --profile full --profile auth down -v
    ;;
  status)
    $COMPOSE ps
    docker stats --no-stream $($COMPOSE ps -q)
    ;;
  logs)
    $COMPOSE logs -f --tail 100 "$@"
    ;;
  *)
    echo "usage: scripts/lite.sh up|seed|demo|smoke|ux|down|reset|status|logs [service]" >&2
    exit 2
    ;;
esac
