#!/usr/bin/env bash
# Laboratory 5.1: checks the running application. It records one test payment,
# then removes and recreates the containers to prove that data survives.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-fees-desk}
url=http://127.0.0.1:8080
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
score=0
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
docker compose config -q 2>/dev/null || {
  echo "No valid compose.yaml in $dir. Run: docker compose config"; exit 2; }

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
status() { docker inspect -f "$2" "$(docker compose ps -q "$1")" 2>/dev/null; }
all_running() {
  local s; for s in web api worker db queue; do
    [ "$(status $s '{{.State.Status}}')" = running ] || return 1; done; }
all_healthy() {
  local s; for s in api db queue; do
    [ "$(status $s '{{.State.Health.Status}}')" = healthy ] || return 1; done; }
page()     { curl -s -m 5 "$url" | grep -q "<strong>$code</strong>"; }
answers()  { curl -sf -m 5 -o /dev/null "$url"; }  # needs a moment after a start
own_code() { all_running && wait_for answers && page; }
amount=$(( 100000 + RANDOM ))
# succeeds when the test payment is listed with a receipt number
receipted() { curl -s -m 5 "$url" |
              grep -qE "<td>$amount</td><td>RCT-[0-9]{6}</td>"; }
wait_for()  { local i; for i in $(seq 30); do
                "$@" && return 0; sleep 1; done; return 1; }
payment()   { answers && curl -s -m 5 -o /dev/null -d "student=Lab Check&amount=$amount" \
                "$url/payments" && wait_for receipted; }
db_hidden() { all_running && ! docker compose exec -T web \
                node -e 'require("net").connect(5432,"db")
                  .on("connect",()=>process.exit(0))
                  .on("error",()=>process.exit(1))
                  .setTimeout(3000,()=>process.exit(1))' 2>/dev/null; }
survives()  { receipted && docker compose down >/dev/null 2>&1 &&
              docker compose up -d >/dev/null 2>&1 && wait_for receipted; }

check 2 "all five services are running"                      all_running
check 2 "api, db and queue report that they are healthy"     all_healthy
check 1 "the page shows your own school code, $code"      own_code
check 2 "a payment passes through every service"             payment
check 1 "the web service cannot reach the database directly" db_hidden
check 2 "payments survive when containers are replaced"      survives

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
