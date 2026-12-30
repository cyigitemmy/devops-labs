#!/usr/bin/env bash
# Laboratory 13.2: checks the scaling and the maintenance. It changes nothing.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
exec python3 "$here/check.py" "$user" "$(printf 'SCH-%04d' $((number % 10000)))"
