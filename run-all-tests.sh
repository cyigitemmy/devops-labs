#!/usr/bin/env bash
# Runs every author's test. Needs Docker, Python 3, and free ports 5000 and 8080.
cd "$(dirname "$0")" || exit 1
bad=0
for t in lab*/test_*.sh; do
  echo "== $t"
  bash "$t" || bad=1
done
[ "$bad" = 0 ] && echo "All laboratory checkers passed." || echo "At least one test failed."
exit "$bad"
