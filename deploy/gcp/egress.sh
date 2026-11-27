#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"

deny="$ANTARA_NAME-deny-egress"
inside="$ANTARA_NAME-allow-egress-inside"
case "${1:-}" in
  lock)
    gc compute firewall-rules describe "$inside" >/dev/null 2>&1 || gc compute firewall-rules create "$inside" \
      --network "$ANTARA_NAME" --target-tags "$ANTARA_NAME" --direction EGRESS --priority 1000 \
      --allow all --destination-ranges "$SUBNET_CIDR" >/dev/null
    gc compute firewall-rules describe "$deny" >/dev/null 2>&1 || gc compute firewall-rules create "$deny" \
      --network "$ANTARA_NAME" --target-tags "$ANTARA_NAME" --direction EGRESS --priority 2000 \
      --action DENY --rules all --destination-ranges 0.0.0.0/0 >/dev/null
    echo "Egress locked: nodes can only reach $SUBNET_CIDR"
    ;;
  unlock)
    gc compute firewall-rules delete "$deny" >/dev/null 2>&1 || true
    echo "Egress OPEN (break-glass). Run '$0 lock' when done."
    ;;
  status)
    gc compute firewall-rules list --filter "network~/$ANTARA_NAME\$ AND direction=EGRESS" \
      --format 'table(name,priority,denied[].IPProtocol.list():label=DENY,allowed[].IPProtocol.list():label=ALLOW,destinationRanges.list())'
    ;;
  *)
    echo "usage: $0 lock|unlock|status" >&2
    exit 1
    ;;
esac
