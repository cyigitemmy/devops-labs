#!/usr/bin/env bash
# Laboratory 11.2: checks production, Jenkins and Gitea. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-ci}; prod=/srv/fees-desk; page=http://127.0.0.1:8090
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
score=0; jenkins=http://jenkins:8088; gitea=http://gitea:3000
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
password=$(cat secrets/admin_password 2>/dev/null)

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
get() { curl --noproxy '*' -gfsS -m 10 "$@" 2>/dev/null; }
repo() { get -u "$user:$password" "$gitea/api/v1/repos/$user/fees-desk$1"; }
if [[ $(get $page/) != *"<strong>$code</strong>"* ]]; then
  echo "Production at $page does not answer, or it is not the school $code."
  echo "Score 0/10   $user   $(date +%F)"; exit 1
fi

version=$(get -o /dev/null -w '%header{x-version}' $page/)
colour=$(cat $prod/live 2>/dev/null); [ "$colour" = blue ] && old=green || old=blue
image() { docker inspect -f '{{.Config.Image}} {{.State.Running}}' "fees-$1-web-1" 2>/dev/null; }
newest=$(repo '/tags?limit=50' | python3 -c '
import json, sys
tags = {t["name"][1:]: t["commit"]["sha"] for t in json.load(sys.stdin) if t["name"][0] == "v"}
top = max(tags, key=lambda v: [int(n) for n in v.split(".")])
print(top, tags[top])' 2>/dev/null)
# One line for each build of main: number, result and the last word about a deployment
builds=$(for n in $(get -u "admin:$password" "$jenkins/job/fees/job/main/api/json?tree=builds[number]" |
    grep -oE '"number":[0-9]+' | cut -d: -f2 | head -n 15); do
  echo "$n $(get -u "admin:$password" "$jenkins/job/fees/job/main/$n/api/json?tree=result")" \
    "$(get -u "admin:$password" "$jenkins/job/fees/job/main/$n/consoleText" |
       grep -oE '(LIVE|ROLLED BACK|REFUSED) +[0-9]+\.[0-9]+\.[0-9]+' | tail -n 1 | tr -s ' ')"
done)
bad=$(sed -n 's/.*"FAILURE".* ROLLED BACK //p' <<<"$builds" | head -n 1)

answers() { [ "$version" != dev ] && [ "$(image "$colour")" = "localhost:5000/fees-web:$version true" ]; }
current() { [ "$version" = "${newest% *}" ] && [ "$(docker image inspect -f \
  '{{index .Config.Labels "school.code"}} {{index .Config.Labels "org.opencontainers.image.revision"}}' \
  "localhost:5000/fees-web:$version" 2>/dev/null)" = "$code ${newest#* }" ]; }
by_jenkins() { grep -q "\"SUCCESS\".* LIVE $version\$" <<<"$builds"; }
stopped() { [ -n "$bad" ] && [ "$bad" != "$version" ] && [ -n "$(repo "/tags/v$bad")" ]; }
search() { local a b
  a=$(get "$page/?family=Bello") && b=$(get "$page/?family=Zainab") &&
  [[ $a == *"Amina Bello"* && $a != *"<td>Zainab"* && $b == *"<td>Zainab"* && $b != *"Amina Bello"* ]]; }
ready() { local other; other=$(image "$old")
  [[ $other == *" true" && $other != *":$version "* && $other != *":${bad:-none} "* ]]; }
closed() {  # one open port only, and the password is not in the project
  local ports secret; ports=$(docker ps --filter name='^fees-(prod|blue|green)-' --format '{{.Ports}}' | grep -oE '[0-9.]+:[0-9]+->' | sort -u)
  secret=$(sed -n 's/^DB_PASSWORD=//p' $prod/.env)
  [ "$ports" = "127.0.0.1:8090->" ] && [ -n "$secret" ] &&
  ! git -C fees-desk grep -qF "$secret" "$(git -C fees-desk rev-parse HEAD)" -- &&
  [ "$(stat -c %a $prod/.env)" = 640 ]; }

check 1 "production answers with version ${version:-?}"               answers
check 2 "this is your newest release, built from its commit"    current
check 2 "Jenkins put it into production, not a person"          by_jenkins
check 2 "a bad version (${bad:-none yet}) was taken back by itself"      stopped
check 1 "the search works, also for a payer with one name"      search
check 1 "an older good version is running, ready for a rollback" ready
check 1 "only the balancer can be reached; the password is safe" closed

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
