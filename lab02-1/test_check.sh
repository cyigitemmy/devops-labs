#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
trap 'rm -rf "$t"' EXIT
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
new() { rm -rf evidence; "$here/start.sh" ada-dev >/dev/null; }
solve() { new; (cd evidence && "$here/solution/investigate.sh"); }
set_answer() { sed -i "s|^$1=.*|$1=$2|" evidence/answers.txt; }

new; expect 0 "nothing done"
solve; sleep 2; expect 10 "correct answer"
expect 1 "another learner's work" someone-else
solve; set_answer server_errors "$(grep -c ' 50[0-9] ' evidence/logs/access.log)"
expect 8 "errors matched as text, in one log only"
solve; set_answer bytes_sent "$(awk '{s+=$10} END {print s}' evidence/logs/access.log)"
expect 9 "bytes of failed answers included"
solve; set_answer largest_file "$(find evidence/uploads -type f -printf "%s uploads/%f\n" | sort -rn | head -1 | cut -d" " -f2-)"
expect 9 "hidden files forgotten"
solve; sed -i 's/old-db/db1/' evidence/etc/portal.conf; expect 9 "the comment was changed too"
solve; tar czf evidence/logs.tar.gz -C evidence/logs .; expect 9 "archive without its folder"
solve; : > evidence/logs/access.log; expect 10 "log emptied after the work was done"

ok=0; for i in $(seq 40); do
  rm -rf evidence; "$here/start.sh" "user$i" >/dev/null
  (cd evidence && "$here/solution/investigate.sh") && "$here/check.sh" "user$i" >/dev/null &&
    ok=$((ok + 1)); done
if [ "$ok" = 40 ]; then echo "ok    correct answers for 40 different learners"
else echo "WRONG only $ok of 40 learners pass"; bad=1; fi
exit "$bad"
