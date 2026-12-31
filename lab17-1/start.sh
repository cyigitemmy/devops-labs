#!/usr/bin/env bash
# Laboratory 17.1: writes your starting files into the folder monitoring.
# Run it in the folder prod of Laboratory 13.1. Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -d chart/templates ] || { echo "Run this in the folder prod. If you have none: app.sh"; exit 1; }
[ ! -e monitoring ] || { echo "The folder monitoring exists already."; exit 1; }
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
found=$(kubectl --context kind-devops -n fees get configmap fees -o jsonpath='{.data.SCHOOL_CODE}') ||
  { echo "Fees Desk is not in the cluster. See Part 1."; exit 1; }
[ "$found" = "$code" ] || { echo "The cluster has the school $found, and yours is $code."; exit 1; }
cp -r "$here/start" monitoring
echo "Ready in the folder monitoring."
