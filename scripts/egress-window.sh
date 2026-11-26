#!/usr/bin/env sh
set -e
export KUBECONFIG="${KUBECONFIG:-$HOME/273-Antara/deploy/local/.kube/kubeconfig.yaml}"
case "$1" in
  open)
    kubectl -n antara patch networkpolicy egress-open-window --type merge \
      -p '{"metadata":{"annotations":{"antara.dev/open-until":null}},"spec":{"egress":[{"to":[{"ipBlock":{"cidr":"0.0.0.0/0"}}]}]}}'
    echo "Boundary OPEN: every Antara pod can now reach the internet. Close it with: $0 close"
    ;;
  close)
    kubectl -n antara patch networkpolicy egress-open-window --type merge -p '{"spec":{"egress":null}}'
    echo "Boundary sealed again"
    ;;
  *)
    echo "usage: $0 open|close" >&2
    exit 2
    ;;
esac
