#!/usr/bin/env bash
# Runs every author's test. Needs Docker, Python 3, and free ports 4566, 5000, 8000, 8080, 8090, 8092, 8101 and 8102.
# Usage: ./run-all-tests.sh [pattern], for example "lab08*". Without one: all.
cd "$(dirname "$0")" || exit 1
bad=0; out=$(mktemp)

report() {  # on GitHub, show the first problem on the run's own page
  [ -n "${GITHUB_ACTIONS:-}" ] || return 0
  local text; text=$(grep -m1 -A60 '^WRONG' "$out" || tail -n 40 "$out")
  printf '### %s\n```\n%s\n```\n' "$1" "$text" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
  # the reason is usually at the end, so keep the first line and the last part
  [ "${#text}" -le 3000 ] || text="${text%%$'\n'*}"$'\n...\n'"${text: -2900}"
  text=${text//'%'/%25}; text=${text//$'\r'/}
  echo "::error title=$1::${text//$'\n'/%0A}"
}

# shellcheck disable=SC2231  # the pattern must be expanded here
for t in ${1:-lab*}/test_*.sh; do
  echo "== $t"
  bash "$t" 2>&1 | tee "$out"
  [ "${PIPESTATUS[0]}" = 0 ] || { bad=1; report "$t"; }
done
[ "$bad" = 0 ] && echo "All laboratory checkers passed." || echo "At least one test failed."
exit "$bad"
