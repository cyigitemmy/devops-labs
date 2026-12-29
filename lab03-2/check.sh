#!/usr/bin/env bash
# Laboratory 3.2: asks each service for an answer. It changes nothing.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'CLN-%04d' $((number % 10000))); score=0
machine=$(hostname -I | tr ' ' '\n' | grep -m1 -E '^[0-9]+\.')

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
answers() {  # answers <service> <host> <port>
  local reply; reply=$(curl -fsS -m 4 "http://$2:$3/" 2>/dev/null) &&
  [[ $reply == *"\"service\": \"$1\""* && $reply == *"\"code\": \"$code\""* ]]; }
by_name()   { answers "$1" "$1.clinic.test" "$2"; }
private()   { by_name "$1" "$2" && ! answers "$1" "$machine" "$2"; }
lasting()   { private reception 8101 &&
  [ "$(systemctl is-enabled clinic-reception 2>/dev/null)" = enabled ]; }
both_ways() { by_name results 8103 && answers results "$machine" 8103; }

check 1 "reception answers, and starts with the machine"      lasting
check 2 "pharmacy answers on port 8102"                       private pharmacy 8102
check 2 "results answers on this machine's own address too"   both_ways
check 2 "billing answers by its name"                         private billing 8104
check 2 "records answers on port 8105"                        private records 8105
check 1 "xray answers with its data"                          private xray 8106

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
