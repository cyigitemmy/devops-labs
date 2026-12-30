#!/usr/bin/env bash
# Installs Helm, after a check that the file is the right one.
set -euo pipefail
cd "$(mktemp -d)"
arch=$(dpkg --print-architecture)       # amd64, or arm64 on a new Mac
file=helm-v4.3.3-linux-$arch.tar.gz
curl -fsSLO "https://get.helm.sh/$file"
curl -fsSL "https://get.helm.sh/$file.sha256sum" | sha256sum -c
tar xzf "$file"
sudo install -m 755 "linux-$arch/helm" /usr/local/bin/helm
helm version --short
