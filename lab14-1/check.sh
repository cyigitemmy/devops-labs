#!/usr/bin/env bash
# Laboratory 14.1: checks your schools, their description and its state.
# It makes plans, and changes nothing. Run it in the folder infra.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
exec python3 "$here/check.py" "$user" "$(printf 'SCH-%04d' $number)"
