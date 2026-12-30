#!/usr/bin/env bash
# Laboratory 12.2: adds the new starting files to your folder k8s.
# Usage: ./start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -f k8s/config.yaml ] || { echo "There is no folder k8s here. Do Laboratory 12.1 first."; exit 1; }
[ -e k8s/gateway.yaml ] && { echo "The files are there already."; exit 1; }
cp "$here"/start/*.yaml k8s/
echo "New in k8s: backup.yaml, gateway.yaml and next.yaml."
