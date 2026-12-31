#!/usr/bin/env bash
# Laboratory 18.2: brings the machinery into an empty cluster: Kyverno, Argo CD, and
# the things that do not lie in Git. Everything else, Argo CD fetches itself.
# Run it in the folder gitops. Usage: ./bootstrap.sh
set -euo pipefail
keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
export HELM_KUBECONTEXT=kind-devops
k() { kubectl --context kind-devops "$@"; }
[ -f argocd/values.yaml ] || { echo "Run this in the folder gitops."; exit 1; }
user=$(git config user.name)

helm upgrade --install kyverno "${KYVERNO_CHART:-oci://ghcr.io/kyverno/charts/kyverno}" \
  --version 3.10.0 --namespace kyverno --create-namespace --wait --timeout 5m \
  --set global.image.registry=ghcr.io --set admissionController.replicas=1 \
  --set backgroundController.enabled=false --set cleanupController.enabled=false \
  --set reportsController.enabled=false \
  --set-file global.caCertificates.data="$keys/ca.crt" >/dev/null 2>&1
helm upgrade --install argocd "${ARGOCD_CHART:-oci://ghcr.io/argoproj/argo-helm/argo-cd}" \
  --version 10.21.2 --namespace argocd --create-namespace --wait --timeout 5m \
  --values argocd/values.yaml >/dev/null

# 1. The key with which Argo CD may read the repository
k -n argocd create secret generic fees-prod --dry-run=client -o yaml \
  --from-literal=type=git --from-literal=url="http://git.local:3000/$user/fees-prod.git" \
  --from-literal=username=argocd --from-file=password="$keys/reader" |
  k label --local -f - argocd.argoproj.io/secret-type=repository -o yaml | k apply -f - >/dev/null
# 2. The password of the database. It is made once, and kept outside of Git
[ -e "$keys/database" ] || openssl rand -hex 12 | tr -d '\n' > "$keys/database"
k apply -f platform/namespace.yaml >/dev/null
k -n fees create secret generic fees-db --dry-run=client -o yaml \
  --from-file=DB_PASSWORD="$keys/database" | k apply -f - >/dev/null
helm list --all-namespaces
