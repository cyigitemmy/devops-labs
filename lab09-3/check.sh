#!/usr/bin/env bash
# Laboratory 9.3: checks SonarQube and the quality gate. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-ci}
score=0; jenkins=http://jenkins:8088; gitea=http://gitea:3000; sonar=http://127.0.0.1:9000
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
password=$(cat secrets/admin_password 2>/dev/null)

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
get() { curl --noproxy jenkins,gitea,127.0.0.1 -gfsS -m 20 "$@" 2>/dev/null; }
as_admin() { get -u "admin:$password" "$jenkins/$1"; }
ask()  { get -u "admin:Aa1!$password" "$sonar/api/$1"; }
repo() { get -u "$user:$password" "$gitea/api/v1/repos/$user/fees-desk$1"; }
test_json() { python3 -c "import json, sys
d = json.load(sys.stdin)
sys.exit(not ($1))" 2>/dev/null; }
repo '' >/dev/null || {
  echo "Gitea does not answer, or has no repository $user/fees-desk."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }
tip=$(repo /branches/main | python3 -c 'import json, sys
print(json.load(sys.stdin)["commit"]["id"])' 2>/dev/null)

own_password() { ask authentication/validate | test_json 'd["valid"]' &&
  get -u admin:admin "$sonar/api/authentication/validate" | test_json 'not d["valid"]' &&
  ! get -o /dev/null "$sonar/api/components/show?component=fees-desk"; }
own_gate() { ask 'qualitygates/show?name=fees' | test_json \
  '{"coverage", "software_quality_reliability_rating",
    "software_quality_security_rating"} <= {c["metric"] for c in d["conditions"]}' &&
  ask 'qualitygates/get_by_project?project=fees-desk' | test_json 'd["qualityGate"]["name"] == "fees"' &&
  ask 'qualitygates/get_by_project?project=fees-desk-pr' | test_json 'd["qualityGate"]["name"] == "fees"'; }
main_is_good() {  # the newest commit on main was analysed, and the gate is green
  [ -n "$tip" ] && ask 'project_analyses/search?project=fees-desk&ps=1' |
    test_json "d['analyses'][0]['revision'] == '$tip'" &&
  ask 'qualitygates/project_status?projectKey=fees-desk' |
    test_json 'd["projectStatus"]["status"] == "OK"'; }
log_has() { [[ $(as_admin "job/fees/job/$1/$2/consoleText") == *"$3"* ]]; }
stopped() {  # all tests passed, but the gate said no; later the same request passed
  local job build
  while read -r job build; do
    log_has "$job" "$build" "Quality gate is 'ERROR'" && return 0
  done < <(as_admin 'job/fees/api/json?tree=jobs[name,builds[number,result,actions[failCount,totalCount]]]' |
    python3 -c '
import json, sys
for j in json.load(sys.stdin)["jobs"]:
    good = [b["number"] for b in j["builds"] if b["result"] == "SUCCESS"]
    for b in j["builds"]:
        a = {k: v for x in b["actions"] for k, v in x.items()}
        if (j["name"].startswith("PR-") and b["result"] == "FAILURE" and good
                and max(good) > b["number"] and a.get("totalCount") and not a["failCount"]):
            print(j["name"], b["number"])' 2>/dev/null)
  return 1; }
waits() { log_has main lastSuccessfulBuild "Quality gate is 'OK'"; }
no_token() {  # searches every commit in your copy of the project
  local token; token=$(cat secrets/sonar_token 2>/dev/null)
  [ -n "$token" ] && [ -d fees-desk/.git ] &&
  [ -z "$(git -C fees-desk log --all --format=%h -S "$token")" ]; }

check 1 "SonarQube needs a login, and not admin/admin"      own_password
check 2 "both projects use your quality gate, fees"         own_gate
check 2 "the newest commit on main passed the gate"         main_is_good
check 3 "the gate stopped code whose tests had all passed"  stopped
check 1 "the pipeline of main waits for the gate"           waits
check 1 "the SonarQube token is in no commit"               no_token

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
