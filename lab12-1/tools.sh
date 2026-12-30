#!/usr/bin/env bash
# Installs kind and kubectl, after a check that the files are the right ones.
set -euo pipefail
cd "$(mktemp -d)"
arch=$(dpkg --print-architecture)       # amd64, or arm64 on a new Mac
kind=https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-$arch
kubectl=https://dl.k8s.io/release/v1.37.0/bin/linux/$arch/kubectl

curl -fsSLO "$kind"
curl -fsSL "$kind.sha256sum" | sha256sum -c
curl -fsSLO "$kubectl"
echo "$(curl -fsSL "$kubectl.sha256")  kubectl" | sha256sum -c

sudo install -m 755 "kind-linux-$arch" /usr/local/bin/kind
sudo install -m 755 kubectl /usr/local/bin/kubectl
kind version; kubectl version --client
