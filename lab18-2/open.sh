#!/usr/bin/env bash
# Opens the page of Argo CD on your machine, until you press Ctrl+C.
set -euo pipefail
echo "Argo CD:     http://127.0.0.1:8090   user admin, password $(
  kubectl --context kind-devops -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath='{.data.password}' | base64 -d)"
echo "Git server:  http://127.0.0.1:3001   password $(cat "${GITOPS_KEYS:-$HOME/.gitops-lab}/owner")"
exec kubectl --context kind-devops -n argocd port-forward service/argocd-server 8090:80 >/dev/null
