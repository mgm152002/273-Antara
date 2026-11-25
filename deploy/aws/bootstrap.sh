#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
source "$STATE_FILE"

address() {
  aws ec2 describe-instances --instance-ids "$1" --query "Reservations[0].Instances[0].$2" --output text
}
worker_ip=$(address "$WORKER_ID" PublicIpAddress)
server_private=$(address "$SERVER_ID" PrivateIpAddress)
prepare="printf 'fs.inotify.max_user_instances=1024\nfs.inotify.max_user_watches=524288\n' \
  | sudo tee /etc/sysctl.d/90-antara.conf >/dev/null && sudo sysctl -q --system"

until ssh_node "$PUBLIC_IP" true 2>/dev/null; do sleep 5; done
ssh_node "$PUBLIC_IP" "$prepare && curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION='$K3S_VERSION' sh -s - server \
  --node-name antara-server --disable=metrics-server --write-kubeconfig-mode=644 --tls-san=$PUBLIC_IP"
token=$(ssh_node "$PUBLIC_IP" sudo cat /var/lib/rancher/k3s/server/node-token)

until ssh_node "$worker_ip" true 2>/dev/null; do sleep 5; done
ssh_node "$worker_ip" "$prepare && curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION='$K3S_VERSION' \
  K3S_URL='https://$server_private:6443' K3S_TOKEN='$token' sh -s - agent --node-name antara-worker \
  --node-label=antara.dev/tier=workers --node-taint=antara.dev/workers-only=true:NoSchedule"

ssh_node "$PUBLIC_IP" cat /etc/rancher/k3s/k3s.yaml | sed "s/127.0.0.1/$PUBLIC_IP/" > "$KUBECONFIG"
chmod 600 "$KUBECONFIG"
until [ "$(kubectl get nodes --no-headers 2>/dev/null | grep -c ' Ready')" -ge 2 ]; do sleep 3; done
kubectl apply --server-side -f "https://github.com/kedacore/keda/releases/download/v${KEDA_VERSION}/keda-${KEDA_VERSION}.yaml" >/dev/null
kubectl -n keda rollout status deploy/keda-operator --timeout=300s
kubectl get nodes -o wide
