#!/usr/bin/env bash
# Laboratory 14.2: checks the network, its description and its state. It changes nothing.
# Run it in the folder aws.
# Usage: ./check.sh <username>         the score
#        ./check.sh <username> clean   is everything removed?
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [clean]}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
exec python3 "$here/check.py" "$user" "$(printf 'fees-state-%04d-' $number)" "${2:-score}"
