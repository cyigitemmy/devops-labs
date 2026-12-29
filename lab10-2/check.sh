#!/usr/bin/env bash
# Laboratory 10.2: checks your network and servers. It changes nothing.
# Usage: ./check.sh <username>         the score
#        ./check.sh <username> clean   is everything removed?
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [clean]}
here=$(cd "$(dirname "$0")" && pwd)
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
ENDPOINT=$(aws configure get endpoint_url) exec python3 "$here/check.py" "$user" \
  "10.$((number % 200 + 20))" "${2:-score}"
