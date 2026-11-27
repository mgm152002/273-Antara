#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
source "$STATE_FILE"

worker_ip=$(node_ip antara-worker 'accessConfigs[0].natIP')
server_private=$(node_ip antara-server networkIP)
prepare="printf 'fs.inotify.max_user_instances=1024\nfs.inotify.max_user_watches=524288\n' \
  | sudo tee /etc/sysctl.d/90-antara.conf >/dev/null && sudo sysctl -q --system"

until ssh_node "$PUBLIC_IP" true 2>/dev/null; do sleep 5; done
[ "${1:-}" = worker ] || ssh_node "$PUBLIC_IP" "$prepare && curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION='$K3S_VERSION' sh -s - server \
  --node-name antara-server --disable=metrics-server --write-kubeconfig-mode=644 --tls-san=$PUBLIC_IP"
token=$(ssh_node "$PUBLIC_IP" sudo cat /var/lib/rancher/k3s/server/node-token)

until ssh_node "$worker_ip" true 2>/dev/null; do sleep 5; done
ssh_node "$worker_ip" "$prepare && curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION='$K3S_VERSION' \
  K3S_URL='https://$server_private:6443' K3S_TOKEN='$token' sh -s - agent --node-name antara-worker \
  --node-label=antara.dev/tier=workers --node-taint=antara.dev/workers-only=true:NoSchedule"

ssh_node "$PUBLIC_IP" cat /etc/rancher/k3s/k3s.yaml | sed "s/127.0.0.1/$PUBLIC_IP/" > "$KUBECONFIG"
chmod 600 "$KUBECONFIG"
until [ "$(kubectl get nodes --no-headers 2>/dev/null | grep -c ' Ready')" -ge 2 ]; do sleep 3; done
if [ "${1:-}" = worker ]; then
  paths=$(kubectl get pv -o json | python3 -c '
import json, sys
for pv in json.load(sys.stdin)["items"]:
    terms = pv["spec"].get("nodeAffinity", {}).get("required", {}).get("nodeSelectorTerms", [])
    nodes = [value for term in terms for rule in term.get("matchExpressions", []) for value in rule.get("values", [])]
    path = (pv["spec"].get("hostPath") or pv["spec"].get("local") or {}).get("path")
    if "antara-worker" in nodes and path:
        print(path, end=" ")
')
  [ -z "$paths" ] || ssh_node "$worker_ip" "sudo mkdir -p $paths && sudo chmod 0777 $paths"
  kubectl get nodes -o wide
  exit 0
fi
kubectl apply --server-side -f "https://github.com/kedacore/keda/releases/download/v${KEDA_VERSION}/keda-${KEDA_VERSION}.yaml" >/dev/null
kubectl -n keda rollout status deploy/keda-operator --timeout=300s
kubectl get nodes -o wide
