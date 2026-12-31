#!/usr/bin/env bash
# Laboratory 20.2: looks at the whole platform, from the first commit to the last backup.
# It changes nothing. Run it in the folder master. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
[ -d company ] && [ -d docs ] || { echo "Run this in the folder master, after up.sh."; echo "Score 0/10"; exit 1; }
exec python3 "$(dirname "$0")/check.py" "$user" "$code"
