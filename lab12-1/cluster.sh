#!/usr/bin/env bash
# Starts or removes the practice cluster "devops" with kind, and lets its nodes
# use your own registry (localhost:5000, Laboratory 8.2).
# Usage: ./cluster.sh up|down
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
for tool in docker kind kubectl; do
  command -v $tool >/dev/null || { echo "$tool is missing. See Part 1 of the laboratory."; exit 1; }; done
case ${1:-} in
  up)
    kind get clusters 2>/dev/null | grep -qx devops && { echo "The cluster devops is there already."; exit; }
    docker start registry >/dev/null 2>&1 || docker run -d --name registry \
      -p 127.0.0.1:5000:5000 -v registry-data:/var/lib/registry registry:3 >/dev/null
    kind create cluster --config "$here/cluster.yaml" --wait 180s
    # Inside a node, "localhost" is the node itself. Show it the way to the registry.
    docker network connect kind registry 2>/dev/null || true
    for node in $(kind get nodes --name devops); do
      docker exec -i "$node" sh -c 'mkdir -p /etc/containerd/certs.d/localhost:5000 &&
        cat > /etc/containerd/certs.d/localhost:5000/hosts.toml' <<'T'
[host."http://registry:5000"]
T
    done
    kubectl wait --for=condition=Ready nodes --all --timeout=180s ;;
  down)
    kind delete cluster --name devops ;;
  *) echo "Usage: ./cluster.sh up|down"; exit 1 ;;
esac
