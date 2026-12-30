#!/usr/bin/env bash
# Asks a page again and again, and counts who has answered.
# Usage: ask.sh <address> [seconds]
set -uo pipefail
page=${1:?Usage: ask.sh <address> [seconds]}; end=$((SECONDS + ${2:-20}))
while [ $SECONDS -lt $end ]; do
  curl --noproxy '*' -fs -m 5 "$page" || echo "NO ANSWER"
  sleep 0.1
done | sort | uniq -c
