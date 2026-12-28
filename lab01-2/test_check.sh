#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
# The right answers are worked out separately, in Python.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t"; bad=0
solve() {  # solve <folder> [median|mean]
  python3 - "$1" "${2:-median}" <<'P'
import csv, statistics as st, sys
from datetime import datetime as D
d, how = sys.argv[1], getattr(st, sys.argv[2])
p = lambda s: D.strptime(s, "%Y-%m-%d %H:%M")
r = list(csv.DictReader(open(f"{d}/deployments.csv")))
lead = how((p(x["deployed"]) - p(x["committed"])).total_seconds() / 3600 for x in r)
rec = how((p(x["restored"]) - p(x["deployed"])).total_seconds() / 60 for x in r if x["failed"] == "yes")
n = len(r); f = sum(x["failed"] == "yes" for x in r); w = sum(x["reason"] == "fix" for x in r)
open(f"{d}/answers.txt", "w").write(
    f"change_lead_time_hours={lead}\ndeployments_per_week={n/4}\nrecovery_time_minutes={rec}\n"
    f"change_fail_percent={round(100*f/n)}\nrework_percent={round(100*w/n)}\n")
P
}
expect() {  # expect <score> <case> <username> <folder>
  out=$("$here/check.sh" "$3" "$4"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"; else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi
}
"$here/start.sh" ada-dev a >/dev/null
expect 0 "nothing done" ada-dev a
solve a; expect 10 "correct answer" ada-dev a
expect 0 "copied from another learner" someone-else a
solve a mean; expect 8 "average used instead of median" ada-dev a
cp -r a b; grep -v ',yes,' a/deployments.csv > b/deployments.csv; solve a; cp a/answers.txt b/
expect 0 "failed deployments deleted from the log" ada-dev b
same=0; for i in $(seq 40); do "$here/start.sh" "user$i" "u$i" >/dev/null; solve "u$i"
  "$here/check.sh" "user$i" "u$i" >/dev/null && same=$((same + 1)); done
[ "$same" = 40 ] && echo "ok    correct answers for 40 different learners" || { echo "WRONG only $same of 40 learners"; bad=1; }
exit $bad
