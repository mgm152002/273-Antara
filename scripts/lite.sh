#!/usr/bin/env sh
# Scaled-down local stack for UI/UX review: 8 small containers, the 1.5B model on the host's Ollama.
# Usage: scripts/lite.sh up | seed | down | reset | status | logs [service]
set -e
cd "$(dirname "$0")/.."
COMPOSE="docker compose -p antara-lite -f deploy/compose/docker-compose.yml -f deploy/compose/docker-compose.lite.yml"
URL="http://localhost:8010"
CHAT_MODEL="${LLM_MODEL:-qwen2.5:1.5b}"
EMBED_MODEL="${EMBEDDING_MODEL:-nomic-embed-text}"
command="${1:-}"
[ $# -gt 0 ] && shift

case "$command" in
  up)
    command -v ollama > /dev/null || { echo "install Ollama first: https://ollama.com" >&2; exit 1; }
    curl -fs http://localhost:11434/api/tags > /dev/null || { echo "start Ollama first (ollama serve)" >&2; exit 1; }
    for model in "$CHAT_MODEL" "$EMBED_MODEL"; do
      ollama list | grep -q "^$model" || ollama pull "$model"
    done
    $COMPOSE "$@" up -d --build
    printf 'waiting for the API'
    for _ in $(seq 1 60); do
      curl -fs "$URL/healthz" > /dev/null 2>&1 && break
      printf '.'
      sleep 2
    done
    echo
    echo "helpdesk  $URL"
    echo "ops       $URL/ops"
    echo "temporal  http://localhost:8243"
    echo "next: scripts/lite.sh seed"
    ;;
  seed)
    ANTARA_URL="$URL" scripts/seed.sh
    ;;
  down)
    $COMPOSE --profile full --profile auth down "$@"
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
    echo "usage: scripts/lite.sh up|seed|down|reset|status|logs [service]" >&2
    exit 2
    ;;
esac
