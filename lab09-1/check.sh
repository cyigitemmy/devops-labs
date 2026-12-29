#!/usr/bin/env bash
# Laboratory 9.1: checks Jenkins, Gitea and the registry. It changes nothing.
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
status() { curl --noproxy jenkins -s -m 10 -o /dev/null -w '%{http_code}' "$1"; }
as_admin() { get -u "admin:$password" "$jenkins/$1"; }
as_user()  { get -u "$user:$password" "$gitea/api/v1/repos/$user/fees-desk/$1"; }
in_registry() {  # in_registry <commit>: are all three images there?
  local s; for s in web api worker; do
    get -o /dev/null -H 'Accept: application/vnd.oci.image.index.v1+json,application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json' \
      "http://127.0.0.1:5000/v2/fees-$s/manifests/${1:0:12}" || return 1; done; }

# One line for each finished build: result, commit, failed tests, all tests
builds=$(as_admin 'job/fees-desk/api/json?tree=builds[result,actions[lastBuiltRevision[SHA1],failCount,totalCount]]' |
  python3 -c '
import json, sys
for b in json.load(sys.stdin)["builds"]:
    a = {k: v for x in b["actions"] for k, v in x.items()}
    commit = (a.get("lastBuiltRevision") or {}).get("SHA1", "-")
    print(b["result"], commit, a.get("failCount", 0), a.get("totalCount", 0))
' 2>/dev/null)
tip=$(as_user branches/main | python3 -c 'import json, sys
print(json.load(sys.stdin)["commit"]["id"])' 2>/dev/null)
file=$([ -z "$tip" ] || as_user "raw/Jenkinsfile?ref=$tip")
good=$(awk -v c="${tip:-none}" '$1 == "SUCCESS" && $2 == c' <<<"$builds" | head -1)

needs_login() { [ "$(status $jenkins/)" = 403 ]; }
agent_only() {
  as_admin 'computer/api/json?tree=computer[displayName,numExecutors,offline]' |
    python3 -c 'import json, sys
c = {x["displayName"]: x for x in json.load(sys.stdin)["computer"]}
sys.exit(c["Built-In Node"]["numExecutors"] or c["lab-vm"]["offline"])' 2>/dev/null; }
newest_is_good() { [ -n "$good" ]; }
tests_seen()   { [ "$(cut -d' ' -f4 <<<"$good")" -ge 3 ] 2>/dev/null; }
images_there() { newest_is_good && in_registry "$tip"; }
labelled() { local s; newest_is_good || return 1
  for s in web api worker; do
    [ "$(docker image inspect -f '{{index .Config.Labels "school.code"}}' \
      "localhost:5000/fees-$s:${tip:0:12}" 2>/dev/null)" = "$code" ] || return 1
  done; }
red_not_pushed() {  # a commit with a failed test, and none of its images
  local c; while read -r c; do
    grep -q "^SUCCESS $c " <<<"$builds" || in_registry "$c" || return 0
  done < <(awk '$1 == "FAILURE" && $3 > 0 {print $2}' <<<"$builds")
  return 1; }
no_secret() { local s; [ -n "$file" ] || return 1
  for s in secrets/*_password; do [[ $file != *"$(cat "$s")"* ]] || return 1; done; }

check 1 "Jenkins shows nothing without a login"            needs_login
check 1 "builds run on lab-vm, never on the controller"    agent_only
check 2 "the newest commit on main was built successfully" newest_is_good
check 1 "its test results are recorded in Jenkins"         tests_seen
check 2 "its three images are in the registry"             images_there
check 1 "the images carry your own label, $code"        labelled
check 1 "a commit with a failed test pushed no image"      red_not_pushed
check 1 "the Jenkinsfile contains no password"             no_secret

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
