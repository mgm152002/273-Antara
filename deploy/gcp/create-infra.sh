#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
TEAM_CIDR="${TEAM_CIDR:-$(curl -s https://api.ipify.org)/32}"
if [ "${1:-}" != worker ]; then
[ -f "$STATE_FILE" ] && { echo "Already created; see $STATE_FILE" >&2; exit 1; }

gc services enable compute.googleapis.com
gc compute networks create "$ANTARA_NAME" --subnet-mode custom
gc compute networks subnets create "$ANTARA_NAME" --network "$ANTARA_NAME" --region "$GCP_REGION" \
  --range "$SUBNET_CIDR"

rule() { gc compute firewall-rules create "$ANTARA_NAME-$1" --network "$ANTARA_NAME" --target-tags "$ANTARA_NAME" "${@:2}"; }
rule admin --direction INGRESS --allow tcp:22,tcp:6443 --source-ranges "$TEAM_CIDR"
rule web --direction INGRESS --allow tcp:80,tcp:443 --source-ranges 0.0.0.0/0
rule internal --direction INGRESS --allow all --source-ranges "$SUBNET_CIDR"

[ -f "$KEY_FILE" ] || ssh-keygen -q -t ed25519 -N "" -C antara -f "$KEY_FILE"
chmod 600 "$KEY_FILE"

gc compute addresses create "$ANTARA_NAME-ip" --region "$GCP_REGION"
fi
public_ip=$(gc compute addresses describe "$ANTARA_NAME-ip" --region "$GCP_REGION" --format 'value(address)')

launch() {
  gc compute instances create "$1" --zone "${ZONE:-$GCP_ZONE}" --machine-type "$2" \
    --image-family ubuntu-2404-lts-arm64 --image-project ubuntu-os-cloud \
    --boot-disk-size "${DISK_GB}GB" --boot-disk-type "$(disk_type "$2")" \
    --subnet "$ANTARA_NAME" --tags "$ANTARA_NAME" --labels project=antara \
    --metadata "ssh-keys=ubuntu:$(cat "$KEY_FILE.pub")" "${@:3}"
}
launch_worker() {
  for ZONE in $WORKER_ZONES; do
    launch antara-worker "$WORKER_TYPE" && return 0
    echo "No $WORKER_TYPE capacity in $ZONE; trying the next zone" >&2
  done
  return 1
}
[ "${1:-}" = worker ] && { launch_worker; exit 0; }
launch antara-server "$NODE_TYPE" --address "$public_ip"
launch_worker

cat > "$STATE_FILE" <<STATE
PUBLIC_IP=$public_ip
HOST=${public_ip//./-}.sslip.io
STATE
cat "$STATE_FILE"
