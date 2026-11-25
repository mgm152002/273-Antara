#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
source "$STATE_FILE"

read -r -p "Delete both Antara nodes, their disks, the Elastic IP and the network for good? Type 'delete': " answer
[ "$answer" = delete ] || { echo "Nothing deleted"; exit 1; }
aws ec2 terminate-instances --instance-ids "$SERVER_ID" "$WORKER_ID" >/dev/null
aws ec2 wait instance-terminated --instance-ids "$SERVER_ID" "$WORKER_ID"
aws ec2 release-address --allocation-id "$EIP_ALLOCATION"
aws ec2 delete-security-group --group-id "$SG_ID"
aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID"
aws ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID"
aws ec2 delete-subnet --subnet-id "$SUBNET_ID"
aws ec2 delete-vpc --vpc-id "$VPC_ID"
aws ec2 delete-key-pair --key-name "$KEY_NAME"
rm -f "$STATE_FILE" "$KUBECONFIG" "$KEY_FILE"
echo "Everything is deleted; billing for Antara has stopped"
