#!/usr/bin/env bash
# Laboratory 17.2: asks the cluster, Prometheus and the mailbox. It changes nothing.
# Run it in the folder prod. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
