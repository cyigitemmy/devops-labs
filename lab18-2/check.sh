#!/usr/bin/env bash
# Laboratory 18.2: compares Git with the cluster. It makes ONE change, on purpose: it
# sets the web servers to one copy, and watches whether your cluster puts it right.
# Run it in the folder gitops. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
