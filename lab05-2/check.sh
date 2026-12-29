#!/usr/bin/env bash
# Laboratory 5.2: checks the finished repository. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-fees-lab}
fee=$(( 1000 + $(printf '%s' "$user" | cksum | cut -d' ' -f1) % 900 ))
score=0
g() { git -C "$dir" "$@" 2>/dev/null; }
g rev-parse --verify -q main >/dev/null || {
  echo "No lab repository in $dir"; exit 2; }
g show feature/late-fee:fees.conf | grep -qx "late_fee=$fee" || {
  echo "This repository was not created for $user. Score 0/10"; exit 2; }

check() {  # check <marks> <description> <command...>
  local marks=$1 text=$2; shift 2
  if "$@"; then score=$((score + marks)); echo "PASS  [$marks]  $text"
  else echo "FAIL  [0/$marks]  $text"; fi
}
merged()     { g merge-base --is-ancestor feature/late-fee main; }
two_parents(){ g rev-parse --verify -q 'main^2' >/dev/null; }
no_markers() { merged &&
  ! g show main:fees.conf | grep -qE "^(<<<<<<<|=======|>>>>>>>)"; }
both_kept()  { [ "$(g show main:fees.conf)" = "$(printf \
  'currency=NGN\ntuition=85000\nlate_fee=%s\ngrace_days=14' "$fee")" ]; }
own_work()   { [ "$(g log -1 --format=%an main)" = "$user" ]; }
clean()      { merged && [ -z "$(git -C "$dir" status --porcelain 2>&1)" ]; }

check 2 "feature/late-fee is merged into main"      merged
check 2 "the merge is recorded as a merge commit"   two_parents
check 2 "no conflict markers are left in fees.conf" no_markers
check 2 "both changes were kept, with your own fee" both_kept
check 1 "the merge was committed by $user"        own_work
check 1 "the working tree is clean"                 clean

echo "Score $score/10   commit $(g rev-parse --short main)   $(date +%F)"
[ "$score" -eq 10 ]
