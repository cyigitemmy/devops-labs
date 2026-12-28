#!/usr/bin/env bash
# Laboratory 1.2: works out the five measures from your log and compares them
# with your answers. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-delivery}
here=$(cd "$(dirname "$0")" && pwd)
score=0
[ -f "$dir/deployments.csv" ] && [ -f "$dir/answers.txt" ] || {
  echo "No laboratory files in $dir. Run start.sh first."; exit 2; }
[ "$("$here/log.sh" "$user")" = "$(cat "$dir/deployments.csv")" ] || {
  echo "This log is not the original one for $user. Score 0/10"; exit 2; }

seconds() { TZ=UTC date -d "$1" +%s; }
median()  { sort -n | awk '{v[NR]=$1} END {
              print (NR % 2) ? v[(NR+1)/2] : (v[NR/2] + v[NR/2+1]) / 2}'; }
total=0 failed=0 fixes=0 leads="" repairs=""
while IFS=, read -r _ committed deployed reason state restored; do
  total=$((total + 1)); end=$(seconds "$deployed")
  leads+="$(( (end - $(seconds "$committed")) / 3600 ))"$'\n'
  [ "$reason" = fix ] && fixes=$((fixes + 1))
  [ "$state" = yes ] && { failed=$((failed + 1))
    repairs+="$(( ($(seconds "$restored") - end) / 60 ))"$'\n'; }
done < <(tail -n +2 "$dir/deployments.csv")

check() {  # check <name in answers.txt> <right value> <description>
  local given; given=$(sed -n "s/^$1= *\([0-9.][0-9.]*\)%\{0,1\} *$/\1/p" \
    "$dir/answers.txt")
  if [ -n "$given" ] && awk -v a="$given" -v b="$2" \
      'BEGIN {d = a - b; exit !(d <= 0.5 && d >= -0.5)}'
  then score=$((score + 2)); echo "PASS  [2]  $3"
  else echo "FAIL  [0/2]  $3 (you wrote: ${given:-nothing})"; fi
}
percent() { awk -v a="$1" -v b="$total" 'BEGIN {print 100 * a / b}'; }

check change_lead_time_hours "$(printf %s "$leads" | median)" "change lead time"
check deployments_per_week "$((total / 4))" "deployment frequency"
check recovery_time_minutes "$(printf %s "$repairs" | median)" \
  "failed deployment recovery time"
check change_fail_percent "$(percent $failed)" "change fail rate"
check rework_percent "$(percent $fixes)" "deployment rework rate"

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
