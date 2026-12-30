#!/usr/bin/env bash
# Installs Metrics Server, which measures the CPU and memory of nodes and pods.
set -euo pipefail
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server\
/releases/download/v0.9.2/components.yaml
# The nodes of kind have certificates that nobody has signed. Metrics Server
# may accept them here, on your own machine. Never do this in production.
kubectl patch -n kube-system deployment metrics-server --type=json -p '[{"op": "add",
  "path": "/spec/template/spec/containers/0/args/-", "value": "--kubelet-insecure-tls"}]'
kubectl rollout status -n kube-system deployment metrics-server --timeout=180s
