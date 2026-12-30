#!/usr/bin/env bash
# Laboratory 13.1: writes your starting files into the folder prod.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e prod ] && { echo "The folder prod already exists. Move it away first."; exit 1; }
kubectl --context kind-devops get nodes >/dev/null || { echo "Start the cluster first (Part 1)."; exit 1; }
if kubectl --context kind-devops get namespace fees >/dev/null 2>&1; then
  echo "The cluster still has the namespace fees. Start a new cluster (Part 1)."; exit 1; fi
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
cp -r "$here/start" prod
sed -i "s/SCH-0000/$code/" prod/config.yaml
echo "Ready in the folder prod. Your school code is $code."
