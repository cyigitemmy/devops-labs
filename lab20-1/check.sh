#!/usr/bin/env bash
# Laboratory 20.1: orders a new service from your platform, holds the clock, and lets it
# retire again. Apart from that, it changes nothing. It takes up to ten minutes.
# Run it in the folder company. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
[ -x new-service ] || { echo "Run this in the folder company."; echo "Score 0/10"; exit 1; }
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
