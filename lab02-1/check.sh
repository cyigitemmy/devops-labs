#!/usr/bin/env bash
# Laboratory 2.1: checks your answers and the two files that you made.
# It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-evidence}
here=$(cd "$(dirname "$0")" && pwd); score=0
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
right=$(python3 "$here/make.py" "$user" --answers)
fresh=$(mktemp -d); trap 'rm -rf "$fresh"' EXIT
python3 "$here/make.py" "$user" "$fresh/e"

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
answer() {  # answer <name>: the learner's line equals the right one
  local given want
  given=$(sed -n "s/^$1=//p" answers.txt 2>/dev/null | tail -1 | tr -d '\r')
  given=${given#./}; given=${given%"${given##*[![:space:]]}"}
  want=$(sed -n "s/^$1=//p" <<<"$right")
  [ -n "$given" ] && [ "$given" = "$want" ]; }
settings() {  # only the three host names changed; the comment did not
  diff -q <(sed '/^#/!s/old-db\.school\.test/db1.school.test/' "$fresh/e/etc/portal.conf") \
    etc/portal.conf >/dev/null; }
archive() {
  mkdir "$fresh/a" && tar xzf logs.tar.gz -C "$fresh/a" 2>/dev/null &&
  diff -rq "$fresh/e/logs" "$fresh/a/logs" >/dev/null 2>&1; }

check 1 "number of requests"                               answer requests
check 1 "busiest address"                                  answer busiest_address
check 1 "hour with the most server errors"                 answer worst_hour
check 1 "bytes sent in successful answers"                 answer bytes_sent
check 2 "server errors in all three logs"                  answer server_errors
check 1 "largest file, including hidden ones"              answer largest_file
check 1 "file that everyone can change"                    answer open_file
check 1 "portal.conf uses the new database, comment kept"  settings
check 1 "logs.tar.gz holds an exact copy of the logs"      archive

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
