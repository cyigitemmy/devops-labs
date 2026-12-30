#!/usr/bin/env bash
# Laboratory 14.2: writes your starting files into the folder aws.
# Usage: ./start.sh <username> [public key]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [public key]}
key=${2:-$HOME/.ssh/id_ed25519.pub}
here=$(cd "$(dirname "$0")" && pwd); export AWS_PAGER=""
[ -e aws ] && { echo "The folder aws already exists. Move it away first."; exit 1; }
[ -f "$key" ] || { echo "There is no key $key. Make one with ssh-keygen (Section 3.9)."; exit 1; }
account=$(aws sts get-caller-identity --query Account --output text) ||
  { echo "You are not signed in. See Laboratory 10.1."; exit 1; }
region=$(aws configure get region) || { echo "Set your region: aws configure set region eu-north-1"; exit 1; }
if [[ $(aws configure get endpoint_url || true) == *127.0.0.1* ]]; then ip=203.0.113.7   # training cloud
else ip=$(curl -fsS https://checkip.amazonaws.com); fi
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
bucket=$(printf 'fees-state-%04d-%s' $number "$account")
"$here/../lab10-2/start.sh" "$user" >/dev/null; mv network aws; rm aws/ids.env
cp "$here/../lab14-1/start/.gitignore" aws/
cat > aws/backend.hcl <<T
bucket = "$bucket"
region = "$region"
T
cat > aws/terraform.tfvars <<T
owner      = "$user"
net        = "10.$((number % 200 + 20))"
admin_ip   = "$ip"
public_key = "$(cat "$key")"
T
echo "Ready in the folder aws. Your bucket for the state will be $bucket."
