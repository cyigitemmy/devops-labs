#!/usr/bin/env bash
# Author's test of all three laboratories of Chapter 9, one after another, with
# the real Jenkins, Gitea and SonarQube. Needs Docker, sudo, an SSH server and
# Java 21 on this machine, free ports 3000, 5000, 8088 and 9000, and 5 GB of memory.
# JENKINS_IMAGE=<name> skips the build of the Jenkins image.
# THEN=<file> runs the tests in that file in place of 9.3 (see Laboratory 11.2).
# OUT=<folder> keeps the outputs of the checkers and the logs of the builds.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0
t=$(mktemp -d); chmod 755 "$t"; cd "$t" || exit 1
export no_proxy="gitea,jenkins,sonarqube,127.0.0.1,localhost" GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name "$u"; git config --global user.email "$u@example.com"
git config --global push.negotiate false
begin=$(date +%s)
expect() {  # expect <laboratory, such as 09-1> <score> <case> [username]
  local out got; out=$("$labs/lab$1/check.sh" "${4:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check$1-$got.txt"
  if [ "${got:-none}" = "$2" ]; then echo "ok    $1 $3: $got/10"
  else echo "WRONG $1 $3: ${got:-none}, expected $2"; echo "$out"; bad=1; fi; }
say() { if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: $2, expected $1"; bad=1
  if [ "$1 $2" = "SUCCESS FAILURE" ]; then echo "      the reason, from the end of the build log:"; reason < "$t/build.log" 2>/dev/null; fi; fi; }
reason() {  # the lines with errors, or the last ones
  local all; all=$(sed 's/^\[[^]]*\] //; /^ *$/d')
  { grep -iE 'error|failed|refused|timed out|timeout|denied|too many' <<<"$all" || tail -n 12 <<<"$all"; } | tail -n 12 | cut -c1-220 | sed 's/^/      | /'; }
trap 'exit 1' USR1   # stop may be called inside $( ), where exit is not enough
stop() { exec >&2; echo "WRONG $1"
  jenkins job/fees/indexing/consoleText 2>/dev/null | grep -v "^[[:space:]]*at " | tail -n 8 | cut -c1-200
  jenkins computer/lab-vm/logText/progressiveText 2>/dev/null | tr -d '\0' | grep -v "^[[:space:]]*at " | tail -n 15 | cut -c1-200; dc ps -a; dc logs --tail 30 | cut -c1-200; kill -USR1 $$; exit 1; }
dc() { (cd "$t/ci" && docker compose -f compose.yaml $([ -e sonar.yaml ] && echo '-f sonar.yaml') "$@"); }
until_ok() { local n; for ((n = 0; n < $1; n += 3)); do "${@:2}" >/dev/null 2>&1 && return 0; sleep 3; done; return 1; }
up() {
  # Without the plugins of the internet, but by the same way as everybody
  [ -z "${JENKINS_IMAGE:-}" ] || printf 'FROM %s\nCOPY jenkins.yaml /usr/share/jenkins/jenkins.yaml\n' \
    "$JENKINS_IMAGE" > ci/jenkins/Dockerfile
  dc up -d --build > up.log 2>&1 || { tail up.log; stop "the platform did not start"; }
  until_ok 240 agent_online || stop "the agent did not come online"; }
password() { cat ci/secrets/admin_password; }
jenkins() { curl -gfsS -u "admin:$(password)" "http://jenkins:8088/$1"; }
agent_online() { jenkins 'computer/lab-vm/api/json?tree=offline' | grep -q '"offline":false'; }
gitea() { curl -fsS -u "$u:$(password)" -H 'Content-Type: application/json' "http://gitea:3000/api/v1/repos/$u/fees-desk$1" "${@:2}"; }
g() { git -C ci/fees-desk "$@"; }
commit() { g add -A; g commit -q -m "$1"; }
push() { g push -q "http://$u:$(password)@gitea:3000/$u/fees-desk.git" "$1" 2>/dev/null; }
pull() { g switch -q main; g pull -q "http://$u:$(password)@gitea:3000/$u/fees-desk.git" main; }
last() {  # last <job>: number, result and commit of its last finished build
  jenkins "$1/api/json?tree=builds[number,result,building,actions[lastBuiltRevision[SHA1]]]" 2>/dev/null | python3 -c '
import json, sys
for b in json.load(sys.stdin)["builds"]:
    a = {k: v for x in b["actions"] for k, v in x.items()}
    if not b["building"]: print(b["number"], b["result"], a.get("lastBuiltRevision", {}).get("SHA1")); break' 2>/dev/null; }
wait_commit() {  # wait_commit <job>: until the newest commit of main is built
  until_ok 420 eval 'last "'"$1"'" | grep -q "$(g rev-parse HEAD)"' || stop "no build of the newest commit"
  jenkins "$1/lastCompletedBuild/consoleText" > "$t/build.log"; last "$1" | cut -d' ' -f2; }
wait_number() {  # wait_number <job> <number>
  until_ok 420 eval '[ "$(last "'"$1"'" | cut -d" " -f1)" = '"$2"' ]' || stop "$1 has no build $2"
  jenkins "$1/$2/consoleText" > "$t/build.log"
  [ -z "${OUT:-}" ] || cp "$t/build.log" "$OUT/log-$(basename "$1")-$2.txt"
  last "$1" | cut -d' ' -f2; }
request() { gitea /pulls -d "{\"head\": \"$1\", \"base\": \"main\", \"title\": \"$1\"}" |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["number"])'; }
merge() { until_ok 60 gitea "/pulls/$1/merge" -d '{"Do": "merge"}' || stop "pull request $1 cannot be merged"; pull; }

echo "== 9.1"
docker run -d --name registry-test -p 127.0.0.1:5000:5000 registry:3 >/dev/null
[ -z "${GITHUB_ACTIONS:-}" ] || sudo systemctl start ssh
# The machines of GitHub use Java 17 unless we choose another one.
[ -z "${JAVA_HOME_21_X64:-}" ] || sudo ln -sf "$JAVA_HOME_21_X64/bin/java" /usr/bin/java
"$here/start.sh" "$u" || exit 1
(cd ci && "$here/solution/agent.sh")
up; echo "platform ready after $(($(date +%s) - begin)) s"
expect 09-1 0 "no repository yet"
(cd ci && "$here/gitea-setup.sh" "$u") || exit 1
again=$(cd ci && "$here/gitea-setup.sh" "$u"); [[ $again != *created* ]] || { echo "WRONG gitea-setup.sh cannot be repeated"; bad=1; }
expect 09-1 2 "platform started, nothing pushed"
sed 's/SCH-0000/SCH-3559/' "$here/solution/Jenkinsfile" > ci/fees-desk/Jenkinsfile
commit "Add the pipeline"; push main; (cd ci && "$here/solution/job.sh" "$u")
say SUCCESS "$(wait_commit job/fees-desk)" "the first pipeline is green"
expect 09-1 9 "no red build yet"
build() { (cd ci && "$here/solution/job.sh" "$u" build "$1"); }
sed -i "s/'pending'/'waiting'/" ci/fees-desk/web/page.js; commit "Say waiting"; push main; build fees-desk
say FAILURE "$(wait_commit job/fees-desk)" "a failed test stops the pipeline"
expect 09-1 4 "main is broken"
g revert --no-edit HEAD >/dev/null; sed -i 's/SCH-3559/SCH-0001/' ci/fees-desk/Jenkinsfile
echo "// $(password)" >> ci/fees-desk/Jenkinsfile; commit "Bad ideas"; push main; build fees-desk
say SUCCESS "$(wait_commit job/fees-desk)" "the corrected program is green"
expect 09-1 8 "wrong label, and a password in the Jenkinsfile"
sed 's/SCH-0000/SCH-3559/' "$here/solution/Jenkinsfile" > ci/fees-desk/Jenkinsfile; commit "Correct it"; push main; build fees-desk
wait_commit job/fees-desk >/dev/null
before=$(docker ps -q | sort; last job/fees-desk); expect 09-1 10 "correct answer"
say "$before" "$(docker ps -q | sort; last job/fees-desk)" "the checker changes nothing"
expect 09-1 0 "another learner's work" someone-else

echo "== 9.2"
expect 09-2 0 "nothing done"
cat "$labs/lab09-2/solution/gitea-server.yaml" >> ci/jenkins/jenkins.yaml; up
cp -r "$labs/lab09-2/app/." ci/fees-desk/; sed 's/SCH-0000/SCH-3559/' "$labs/lab09-2/solution/Jenkinsfile" > ci/fees-desk/Jenkinsfile
commit "Coverage, versions and releases"; push main; (cd ci && "$labs/lab09-2/solution/job.sh" "$u")
say SUCCESS "$(wait_number job/fees/job/main 1)" "the first release is green"
expect 09-2 5 "one release, no pull request"
g switch -qc summary; cat "$labs/lab09-2/solution/summary.js" >> ci/fees-desk/web/page.js; commit "Add a summary"; push summary; n=$(request summary)
say FAILURE "$(wait_number "job/fees/job/PR-$n" 1)" "code without a test is stopped"
gitea "/pulls/$n/merge" -d '{"Do": "merge"}' >/dev/null 2>&1 && { echo "WRONG a red request could be merged"; bad=1; }
cat "$labs/lab09-2/solution/summary.test.js" >> ci/fees-desk/web/page.test.js; commit "Test the summary"; push summary
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 2)" "with its test it passes"
merge "$n"; say SUCCESS "$(wait_number job/fees/job/main 2)" "the merge makes a release"
sleep 20; say "2" "$(last job/fees/job/main | cut -d' ' -f1)" "the new tag starts no further build"
expect 09-2 10 "correct answer"
build fees/job/main; wait_number job/fees/job/main 3 >/dev/null; expect 09-2 10 "the same commit built again"
gitea /tags -d "{\"tag_name\": \"v1.2.2\", \"target\": \"$(g rev-parse HEAD)\"}" >/dev/null; expect 09-2 6 "two versions for one commit"
gitea /tags/v1.2.2 -X DELETE; gitea /collaborators/robot -X PUT -d '{"permission": "admin"}'; expect 09-2 9 "robot is an administrator"
gitea /collaborators/robot -X PUT -d '{"permission": "write"}'; expect 09-2 0 "another learner's work" someone-else

if [ -n "${THEN:-}" ]; then . "$THEN"; else
echo "== 9.3"
expect 09-3 0 "SonarQube is missing"
[ "$(cat /proc/sys/vm/max_map_count)" -ge 262144 ] || sudo sysctl -qw vm.max_map_count=262144
"$labs/lab09-3/start.sh"; begin9=$(date +%s); dc up -d sonarqube >/dev/null 2>&1
until_ok 300 eval 'curl -s http://127.0.0.1:9000/api/system/status | grep -q "\"UP\""' || stop "SonarQube did not start"
echo "SonarQube ready after $(($(date +%s) - begin9)) s"
(cd ci && "$labs/lab09-3/setup.sh" && "$labs/lab09-3/solution/configure.sh") || stop "SonarQube could not be configured"
up; g switch -qc sonar; cp -r "$labs/lab09-3/app/." ci/fees-desk/; sed 's/SCH-0000/SCH-3559/' "$labs/lab09-3/solution/Jenkinsfile" > ci/fees-desk/Jenkinsfile
commit "Ask SonarQube"; push sonar; n=$(request sonar)
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 1)" "the gate accepts the project"
merge "$n"; say SUCCESS "$(wait_number job/fees/job/main 4)" "main is green"
expect 09-3 7 "no bad change was stopped yet"
g switch -qc total; cat "$labs/lab09-3/solution/total.js" >> ci/fees-desk/web/page.js; cat "$labs/lab09-3/solution/total.test.js" >> ci/fees-desk/web/page.test.js; commit "Add the total"; push total; n=$(request total)
say FAILURE "$(wait_number "job/fees/job/PR-$n" 1)" "the gate stops a bug that the test missed"
sed -i 's/sum =+/sum +=/' ci/fees-desk/web/page.js; commit "Correct the total"; push total
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 2)" "the corrected total passes"
merge "$n"; say SUCCESS "$(wait_number job/fees/job/main 5)" "main is green again"
expect 09-3 10 "correct answer"; expect 09-2 10 "still correct"
curl -fsS -u "admin:Aa1!$(password)" -X POST http://127.0.0.1:9000/api/qualitygates/deselect -d projectKey=fees-desk
expect 09-3 8 "main uses another gate"
fi
memory=$(docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep ^ci- | tr '\n' ' ')
echo "memory: $memory"
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::notice title=${THEN:+With 11.2, }Chapter 9::$memory; $(($(date +%s) - begin)) s"
dc down -v >/dev/null 2>&1; docker rm -fv registry-test >/dev/null; rm -rf "$t"
exit "$bad"
