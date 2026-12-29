#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
trap 'rm -rf "$t"' EXIT
export GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name ada-dev; git config --global user.email ada@example.com
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
new() { rm -rf rescue; "$here/start.sh" "${1:-ada-dev}" >/dev/null; }
solve() { new "$@"; (cd rescue && "$here/solution/rescue.sh") >/dev/null 2>&1; }
p() { git -C rescue/portal "$@" >/dev/null 2>&1; }

new; expect 0 "nothing done"
solve; sleep 1; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
new; b=$(git -C rescue/portal log --format=%H --grep='^Tidy the script$'); p rebase --onto "$b~1" "$b"
expect 0 "published history rewritten with rebase"
new; p merge --no-edit old-release; expect 0 "the whole old release merged"
new; p switch fees-page; p rebase main; p switch main; expect 0 "rebased, but still three commits"
solve; p reset --hard origin/main; expect 4 "work on main thrown away with reset"
solve; echo "first_bad=" > rescue/answers.txt; expect 8 "the bad commit is not named"
solve; p branch -D report; p branch report main; expect 8 "a new branch called report, without the work"
ok=0; for i in $(seq 20); do solve "user$i"; "$here/check.sh" "user$i" >/dev/null && ok=$((ok + 1)); done
if [ "$ok" = 20 ]; then echo "ok    correct answers for 20 different learners"
else echo "WRONG only $ok of 20 learners pass"; bad=1; fi
exit "$bad"
