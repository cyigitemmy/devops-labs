#!/usr/bin/env bash
# Laboratory 5.3: compares your repaired repository with a fresh damaged one.
# It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-rescue}
here=$(cd "$(dirname "$0")" && pwd); score=0
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
g() { git -C "$dir/portal" "$@" 2>/dev/null; }
f() { git -C "$t/f/portal" "$@" 2>/dev/null; }
g rev-parse -q --verify main >/dev/null || { echo "No repository in $dir/portal"; exit 2; }
"$here/start.sh" "$user" "$t/f" >/dev/null
tip=$(f rev-parse main)
g merge-base --is-ancestor "$tip" main || {
  echo "main does not contain the published history that $user received."
  echo "It was made for another username, or published commits were rewritten."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }
bad=$(f log --format=%H --grep='^Tidy the script$' main)
lost=$(f reflog -1 --format=%H --grep-reflog='Add the signature')

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
same() { [ "$(g show "$1:$2")" = "$(f show "$3:$2")" ] && [ -n "$(g show "$1:$2")" ]; }
found() {
  local given; given=$(sed -n 's/^first_bad=//p' "$dir/answers.txt" 2>/dev/null |
    tail -1 | tr -d ' \r')
  [ "${#given}" -ge 7 ] && [[ $bad == "$given"* ]]; }
undone() { [ "$(g show main:total.sh)" = "$(f show "$bad~1:total.sh")" ]; }
recovered() { [ "$(g rev-parse report)" = "$lost" ]; }
tidy_branch() {
  [ "$(g rev-list --count main..fees-page)" = 1 ] &&
  g merge-base --is-ancestor "$tip" fees-page && same fees-page page.html fees-page &&
  [[ ! $(g log -1 --format=%s fees-page) =~ ^(wip|fix) ]]; }
picked() { same main limits.conf old-release &&
  ! g cat-file -e main:OLD.txt && ! g cat-file -e main:theme.conf; }
unstashed() { same main hours.conf 'stash@{0}'; }

check 2 "the commit that broke total.sh is named"            found
check 2 "it is undone, and published history is intact"      undone
check 2 "the deleted branch report is back"                  recovered
check 2 "fees-page is one clean commit on top of main"       tidy_branch
check 1 "main has the time limit, and nothing else, from old-release" picked
check 1 "main has the stashed opening hours"                 unstashed

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
