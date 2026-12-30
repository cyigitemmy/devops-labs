#!/usr/bin/env bash
# Laboratory 14.1: writes your starting files into the folder infra.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e infra ] && { echo "The folder infra already exists. Move it away first."; exit 1; }
for part in web api worker; do for version in 1.3.0 1.3.2; do
  docker image inspect "localhost:5000/fees-$part:$version" >/dev/null 2>&1 ||
    docker pull -q "localhost:5000/fees-$part:$version" >/dev/null 2>&1 ||
    { echo "The image fees-$part:$version is missing. Run ../lab12-1/images.sh first."; exit 1; }
done; done
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
cp -r "$here/start" infra
umask 077
cat > infra/terraform.tfvars <<T
schools = {
  grammar = { port = 8101, code = "$(printf 'SCH-%04d' $number)" }
  girls   = { port = 8102, code = "$(printf 'SCH-%04d' $(((number + 1) % 10000)))" }
}
db_passwords = {
  grammar = "$(openssl rand -hex 12)"
  girls   = "$(openssl rand -hex 12)"
}
T
echo "Ready in the folder infra. The code of your first school is $(printf 'SCH-%04d' $number)."
