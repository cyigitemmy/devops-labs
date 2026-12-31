#!/usr/bin/env bash
# Laboratory 19.2: opens your newest backup in a database of its own, and compares it with
# the living one. It changes nothing in the cluster or in the store.
# Run it in the folder gitops. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
