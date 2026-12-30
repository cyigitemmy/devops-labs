#!/usr/bin/env bash
# Many families at once: opens the page as fast as it can, from several hands.
# Usage: load.sh [seconds] [hands]
set -uo pipefail
page=${PAGE:-http://127.0.0.1:8000}; end=$((SECONDS + ${1:-120}))
for _ in $(seq "${2:-6}"); do
  while [ $SECONDS -lt $end ]; do
    curl --noproxy '*' -s -o /dev/null -m 10 -w '%{http_code}\n' "$page/?hand=[1-50]"
  done &
done | sort | uniq -c
