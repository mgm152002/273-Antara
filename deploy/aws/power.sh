#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
source "$STATE_FILE"

case "${1:-}" in
  start)
    aws ec2 start-instances --instance-ids "$SERVER_ID" "$WORKER_ID" >/dev/null
    aws ec2 wait instance-running --instance-ids "$SERVER_ID" "$WORKER_ID"
    echo "Both nodes running; the app is back at https://$HOST in a few minutes"
    ;;
  stop)
    aws ec2 stop-instances --instance-ids "$SERVER_ID" "$WORKER_ID" >/dev/null
    echo "Stopping both nodes (disks and the Elastic IP are still billed while stopped)"
    ;;
  status)
    aws ec2 describe-instances --instance-ids "$SERVER_ID" "$WORKER_ID" \
      --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,State.Name,InstanceType]' --output table
    ;;
  *) echo "usage: $0 start|stop|status" >&2; exit 1 ;;
esac
