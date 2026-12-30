#!/usr/bin/env bash
# Laboratory 12.2: checks the disk, the backup and the door in the cluster. It changes nothing.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
exec python3 "$here/check.py" "$user" "$(printf 'SCH-%04d' $((number % 10000)))"
