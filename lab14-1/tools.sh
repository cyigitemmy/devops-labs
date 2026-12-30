#!/usr/bin/env bash
# Installs Terraform, after a check that the file is the right one.
set -euo pipefail
cd "$(mktemp -d)"
version=1.17.3
arch=$(dpkg --print-architecture)       # amd64, or arm64 on a new Mac
file=terraform_${version}_linux_$arch.zip
from=https://releases.hashicorp.com/terraform/$version
curl -fsSLO "$from/$file"
curl -fsSL "$from/terraform_${version}_SHA256SUMS" | grep " $file\$" | sha256sum -c
python3 -m zipfile -e "$file" .
sudo install -m 755 terraform /usr/local/bin/terraform
terraform version
