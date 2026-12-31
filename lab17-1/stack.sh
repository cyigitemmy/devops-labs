#!/usr/bin/env bash
# Laboratory 17.1: installs or changes the monitoring stack, with your files
# values*.yaml in the folder monitoring. Run it in the folder prod.
set -euo pipefail
export HELM_KUBECONTEXT=kind-devops
chart=${CHART:-oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack}
files=(); for file in monitoring/values*.yaml; do files+=(-f "$file"); done
[ -f monitoring/values.yaml ] || { echo "There is no monitoring/values.yaml here."; exit 1; }
kubectl --context kind-devops create namespace monitoring 2>/dev/null || true
if ! kubectl --context kind-devops -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  kubectl --context kind-devops -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -hex 12)"; fi
helm upgrade --install monitoring "$chart" --version 96.14.0 \
  --namespace monitoring "${files[@]}" --wait --timeout 10m >/dev/null
helm list --namespace monitoring
