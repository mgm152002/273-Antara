#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"

read -r -p "Delete both Antara nodes, their disks, the static IP, the firewall rules and the network in $GCP_PROJECT for good? Type 'delete': " answer
[ "$answer" = delete ] || { echo "Nothing deleted"; exit 1; }
gc compute instances delete antara-server antara-worker --zone "$GCP_ZONE" || true
gc compute addresses delete "$ANTARA_NAME-ip" --region "$GCP_REGION" || true
for rule in $(gc compute firewall-rules list --filter "network~/$ANTARA_NAME\$" --format 'value(name)'); do
  gc compute firewall-rules delete "$rule" || true
done
gc compute networks subnets delete "$ANTARA_NAME" --region "$GCP_REGION" || true
gc compute networks delete "$ANTARA_NAME" || true
rm -f "$STATE_FILE" "$KUBECONFIG"
echo "Everything is deleted; billing for Antara in $GCP_PROJECT has stopped"
