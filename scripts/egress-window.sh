#!/usr/bin/env sh
set -e
export KUBECONFIG="${KUBECONFIG:-$HOME/273-Antara/deploy/local/.kube/kubeconfig.yaml}"
case "$1" in
  open)
    kubectl apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: egress-open-window
  namespace: antara
spec:
  podSelector: {}
  policyTypes: [Egress]
  egress:
    - to:
        - ipBlock: {cidr: 0.0.0.0/0}
YAML
    echo "Boundary OPEN: every Antara pod can now reach the internet. Close it with: $0 close"
    ;;
  close)
    kubectl -n antara delete networkpolicy egress-open-window --ignore-not-found
    echo "Boundary sealed again"
    ;;
  *)
    echo "usage: $0 open|close" >&2
    exit 2
    ;;
esac
