#!/usr/bin/env bash
# Laboratory 15.2: checks the servers, the repository and the job in Jenkins. It
# changes nothing. Run it in the folder servers, with ANSIBLE_VAULT_PASSWORD_FILE set.
# Usage: ./check.sh <username> [folder ci]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder ci]}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
exec python3 "$here/check.py" "$user" "$(printf 'SCH-%04d' $number)" "${2:-../ci}"
