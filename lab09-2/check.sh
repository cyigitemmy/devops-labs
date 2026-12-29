#!/usr/bin/env bash
# Laboratory 9.2: checks Gitea, Jenkins and the registry. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-ci}
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
score=0; jenkins=http://jenkins:8088; gitea=http://gitea:3000
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
password=$(cat secrets/admin_password 2>/dev/null)
curl --noproxy gitea -fs -m 10 -o /dev/null -u "$user:$password" \
  "$gitea/api/v1/repos/$user/fees-desk" || {
  echo "Gitea does not answer, or has no repository $user/fees-desk."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
get() { curl --noproxy jenkins,gitea,127.0.0.1 -gfsS -m 10 "$@" 2>/dev/null; }
as_admin() { get -u "admin:$password" "$jenkins/$1"; }
repo() { get -u "$user:$password" "$gitea/api/v1/repos/$user/fees-desk$1"; }
test_json() { python3 -c "import json, sys
d = json.load(sys.stdin)
sys.exit(not ($1))" 2>/dev/null; }

# One line for each release tag, oldest first: version and commit
tags=$(repo '/tags?limit=50' | python3 -c '
import json, sys
rows = [(t["name"][1:], t["commit"]["sha"]) for t in json.load(sys.stdin)
        if t["name"].startswith("v")]
for r in sorted(rows, key=lambda r: [int(n) for n in r[0].split(".")]):
    print(*r)' 2>/dev/null)
newest=$(tail -n 1 <<<"$tags"); version=${newest% *}; commit=${newest#* }
main=$(repo '/commits?sha=main&limit=50&stat=false&files=false&verification=false')

protected() { repo /branch_protections/main | test_json \
  'not d["enable_push"] and d["enable_status_check"] and d["status_check_contexts"]'; }
webhook() { repo /hooks | test_json \
  'any(h["active"] and h["config"]["url"] == "http://jenkins:8088/gitea-webhook/post" for h in d)'; }
results() { repo "/commits/$1/statuses?limit=50" | python3 -c 'import json, sys
print({s["status"] for s in json.load(sys.stdin)})' 2>/dev/null; }
gate_worked() {  # a merged pull request: one commit was refused, the last was good
  local pr head sha
  while read -r pr head; do
    [[ $(results "$head") == *success* ]] || continue
    while read -r sha; do
      [ "$sha" != "$head" ] && [[ $(results "$sha") == *failure* ]] && return 0
    done < <(repo "/pulls/$pr/commits?limit=50" | python3 -c 'import json, sys
for c in json.load(sys.stdin): print(c["sha"])')
  done < <(repo '/pulls?state=closed&limit=50' | python3 -c 'import json, sys
for p in json.load(sys.stdin):
    if p["merged"]: print(p["number"], p["head"]["sha"])' 2>/dev/null)
  return 1; }
one_each() {  # at least two versions, no gap, and never two for one commit
  [ "$(wc -l <<<"$tags")" -ge 2 ] || return 1
  [ -z "$(cut -d' ' -f2 <<<"$tags" | sort | uniq -d)" ] || return 1
  local v sha line="" next=0
  while read -r v sha; do
    [ "${v%.*}" = "$line" ] || { line=${v%.*}; next=0; }
    [ "${v##*.}" = "$next" ] && [[ $main == *"\"sha\":\"$sha\""* ]] || return 1
    next=$((next + 1))
  done <<<"$tags"; }
images() { local s; [ -n "$version" ] || return 1
  for s in web api worker; do
    [[ $(get "http://127.0.0.1:5000/v2/fees-$s/tags/list") == *"\"$version\""* ]] &&
    [ "$(docker image inspect -f '{{index .Config.Labels "school.code"}} {{index .Config.Labels "org.opencontainers.image.revision"}}' \
      "localhost:5000/fees-$s:$version" 2>/dev/null)" = "$code $commit" ] || return 1
  done; }
by_push() {
  as_admin 'job/fees/job/main/api/json?tree=builds[result,actions[causes[shortDescription]]]' |
    test_json 'any(b["result"] == "SUCCESS" and "Push event" in str(b["actions"]) for b in d["builds"])'; }
small_rights() {  # robot is no administrator, and writes nothing on main
  repo /collaborators/robot/permission | test_json 'd["permission"] == "write"' &&
  test_json 'd and all(c["commit"]["author"]["name"] != "robot" for c in d)' <<<"$main"; }

check 1 "main accepts only pull requests with a green check"   protected
check 1 "Gitea tells Jenkins about every push"                 webhook
check 2 "the gate stopped a pull request until it was correct" gate_worked
check 2 "each version belongs to one change on main; none is missing"   one_each
check 2 "the images of version ${version:-?} are yours, from its commit" images
check 1 "a push started a successful build of main"            by_push
check 1 "robot is no administrator and commits nothing"        small_rights

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
