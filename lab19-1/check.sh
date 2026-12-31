#!/usr/bin/env bash
# Laboratory 19.1: counts again what your rules say, and compares your load tests with
# what Prometheus saw at the same time. It changes nothing.
# Run it in the folder prod. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
