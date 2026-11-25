#!/usr/bin/env bash
export AWS_REGION="${AWS_REGION:-us-east-2}"
export ANTARA_NAME="${ANTARA_NAME:-antara}"
export VPC_CIDR="${VPC_CIDR:-10.42.0.0/16}"
export SUBNET_CIDR="${SUBNET_CIDR:-10.42.1.0/24}"
export NODE_TYPE="${NODE_TYPE:-m7g.xlarge}"
export DISK_GB="${DISK_GB:-60}"
export K3S_VERSION="${K3S_VERSION:-v1.31.4+k3s1}"
export KEDA_VERSION="${KEDA_VERSION:-2.17.2}"
export KEY_NAME="${KEY_NAME:-antara-key}"
AWS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export AWS_DIR
export STATE_FILE="${STATE_FILE:-$AWS_DIR/.state}"
export KEY_FILE="${KEY_FILE:-$AWS_DIR/$KEY_NAME.pem}"
export KUBECONFIG="$AWS_DIR/.kubeconfig"
ssh_node() { ssh -i "$KEY_FILE" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 "ubuntu@$1" "${@:2}"; }
