#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
source "$STATE_FILE"

case "${1:-}" in
  start)
    for node in antara-server antara-worker; do gc compute instances start "$node" --zone "$(zone_of "$node")" >/dev/null; done
    echo "Both nodes running; the app is back at https://$HOST in a few minutes"
    ;;
  stop)
    for node in antara-server antara-worker; do gc compute instances stop "$node" --zone "$(zone_of "$node")" >/dev/null; done
    echo "Both nodes stopped (disks and the static IP are still billed while stopped)"
    ;;
  status)
    gc compute instances list --filter 'labels.project=antara' --format 'table(name,status,machineType.basename(),networkInterfaces[0].accessConfigs[0].natIP)'
    ;;
  *) echo "usage: $0 start|stop|status" >&2; exit 1 ;;
esac
