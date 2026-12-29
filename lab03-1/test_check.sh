#!/usr/bin/env bash
# Author's test: proves check.sh accepts right plans and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
trap 'rm -rf "$t"' EXIT
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
new() { rm -rf network; "$here/start.sh" "${1:-ada-dev}" >/dev/null; }
solve() { new "$@"; python3 "$here/solution/plan.py" network; }
cidr() { sed -i "s#^$1,[^,]*,#$1,$2,#" network/plan.csv; }
get() { sed -n "s#^$1,\([^,]*\),.*#\1#p" network/plan.csv; }

new; expect 0 "nothing done"
solve; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
solve; cidr web-b "$(get web-a)"; expect 8 "two subnets are the same"
solve; cidr data-a "$(get data-a | cut -d/ -f1)/29"; expect 8 "a subnet is too small"
solve; cidr web-a 192.168.0.0/25; expect 8 "a subnet outside the network"
solve; cidr app-a "$(get app-a | cut -d/ -f1 | sed 's/0$/1/')/23"; expect 1 "not the start of a subnet"
solve; sed -i 's/none/internet-gateway/' network/plan.csv; expect 8 "the database is open to the Internet"
solve; sed -i 's/same_subnet=.*/same_subnet=perhaps/' network/answers.txt; expect 9 "a question is wrong"
solve; { head -1 network/plan.csv; tail -n +2 network/plan.csv | tac; } > p; mv p network/plan.csv
expect 10 "another order of rows"
last=$(sed -n 's/^last_address=//p' network/answers.txt); cidr data-b "${last%.*}.224/27"
expect 10 "a different plan that also works"
ok=0; for i in $(seq 60); do solve "user$i"; "$here/check.sh" "user$i" >/dev/null && ok=$((ok + 1)); done
if [ "$ok" = 60 ]; then echo "ok    correct plans for 60 different learners"
else echo "WRONG only $ok of 60 learners pass"; bad=1; fi
exit "$bad"
