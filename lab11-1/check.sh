#!/usr/bin/env bash
# Laboratory 11.1: checks your service. It changes nothing.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
exec python3 "$here/check.py" "$user" "10.$((number % 200 + 20))" "$(printf 'SCH-%04d' $number)"
