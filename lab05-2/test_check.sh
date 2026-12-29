#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); m=ada-dev; bad=0
expect() {  # expect <score> <case> <user> <folder>
  out=$("$here/check.sh" "$3" "$4"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"; else echo "WRONG $2: $got, expected $1"; bad=1; fi
}
"$here/start.sh" "$m" "$t/a" >/dev/null
expect 0 "nothing done" "$m" "$t/a"
git -C "$t/a" config user.name "$m"; git -C "$t/a" config user.email s@example.com
git -C "$t/a" merge feature/late-fee >/dev/null 2>&1
expect 0 "merge started, not finished" "$m" "$t/a"
cp -r "$t/a" "$t/markers"; git -C "$t/markers" commit -qam x
expect 6 "conflict markers committed" "$m" "$t/markers"
cp -r "$t/a" "$t/ours"; git -C "$t/ours" checkout -q --ours fees.conf; git -C "$t/ours" commit -qam x
expect 8 "one side thrown away" "$m" "$t/ours"
sed -i -e '/^<<<<<<<\|^=======\|^>>>>>>>/d' -e '/^late_fee=0$/d' -e '/^grace_days=0$/d' "$t/a/fees.conf"
fee=$(grep late_fee "$t/a/fees.conf")
printf 'currency=NGN\ntuition=85000\n%s\ngrace_days=14\n' "$fee" > "$t/a/fees.conf"
git -C "$t/a" commit -qam "Merge late fee and grace period"
expect 10 "correct answer" "$m" "$t/a"
expect 0 "copied from another learner" someone-else "$t/a"
exit $bad
