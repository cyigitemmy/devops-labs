#!/usr/bin/env bash
# Laboratory 15.1: checks the two web servers and your playbook. It changes nothing.
# Run it in the folder servers. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
exec python3 "$here/check.py" "$user" "$(printf 'SCH-%04d' $number)"
