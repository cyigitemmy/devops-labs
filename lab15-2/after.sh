# The author's test of Laboratory 15.2. The test of Laboratory 15.1 reads it at its
# end, so that the servers are there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here15=$labs/lab15-2; echo "== 15.2"; vars=group_vars/all/vars.yaml
export GIT_CONFIG_GLOBAL="$t/gitconfig"; git config --global user.name "$u"; git config --global user.email "$u@example.com"
git config --global push.negotiate false; git config --global init.defaultBranch main
git init -q .; git add -A; git commit -qm "The noticeboard, in one file"; old=$(docker exec web1 cat /etc/noticeboard/staff-token)
expect 15-2 0 "no door yet"
cd ..; "$here15/start.sh" || stop "start.sh"; cd servers || exit 1
# roles, the door and the vault
git rm -rqf site.yaml templates files group_vars; cp -r "$here15/solution/." .; mv Jenkinsfile "$t/"; sed -i 's/SCH-0000/SCH-3559/' $vars
openssl rand -hex 16 > "$t/vault-password"; export ANSIBLE_VAULT_PASSWORD_FILE=$t/vault-password
echo "vault_noticeboard_token: $old" > group_vars/all/vault.yaml; ansible-vault encrypt group_vars/all/vault.yaml >"$t/log" 2>&1 || stop "vault"
play - "three roles"; play 0 "nothing to do with roles"; git add -A; git commit -qm "Three roles and a vault"
expect 15-2 4 "the same password as before is still in the old commits"
echo "vault_noticeboard_token: $(openssl rand -hex 12)" > group_vars/all/vault.yaml; ansible-vault encrypt group_vars/all/vault.yaml >/dev/null 2>&1
play 2 "a new password"; git add -A; git commit -qm "A new password"; expect 15-2 6 "new password, no Jenkins"
ANSIBLE_VAULT_PASSWORD_FILE=/dev/null ansible-playbook site.yaml --check 2>&1 | grep -i -m1 "vault" | cut -c1-120
# Jenkins and Gitea
cd "$t" || exit 1
# The machines of GitHub use Java 17 unless we choose another one, and start.sh wants 21.
if [ -n "${GITHUB_ACTIONS:-}" ]; then sudo systemctl start ssh; [ -z "${JAVA_HOME_21_X64:-}" ] || sudo ln -sf "$JAVA_HOME_21_X64/bin/java" /usr/bin/java
  # Their /etc/environment sends every user to the private folders of "runner". Jenkins gets that of a normal Ubuntu.
  echo 'PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"' | sudo tee /etc/environment >/dev/null; fi
"$labs/lab09-1/start.sh" "$u" >"$t/log" 2>&1 || stop "lab09-1/start.sh"
(cd ci && "$labs/lab09-1/solution/agent.sh")
[ -z "${JENKINS_IMAGE:-}" ] || printf 'FROM %s\nCOPY jenkins.yaml /usr/share/jenkins/jenkins.yaml\n' "$JENKINS_IMAGE" > ci/jenkins/Dockerfile
finish() { (cd "$t/ci" && docker compose down -v) >/dev/null 2>&1; "$here/servers.sh" down >/dev/null; rm -rf "$t"; exit "$bad"; }
(cd ci && docker compose up -d --build) >"$t/log" 2>&1 || stop "Jenkins and Gitea"
api() { curl -gfsS -u "admin:$(cat "$t/ci/secrets/admin_password")" "http://jenkins:8088/$1" 2>/dev/null; }
for _ in {1..80}; do api 'computer/lab-vm/api/json?tree=offline' | grep -q '"offline":false' && break; sleep 3; done
api 'computer/lab-vm/api/json?tree=offline' | grep -q '"offline":false' || stop "the agent is offline: is the SSH server of this machine running?"
(cd ci && "$labs/lab09-1/gitea-setup.sh" "$u") >"$t/log" 2>&1 || stop "gitea-setup.sh"
(cd ci && "$here15/jenkins.sh" "$u" "$t/vault-password") >"$t/log" 2>&1 || stop "jenkins.sh"; cat "$t/log"
(cd ci && "$here15/jenkins.sh" "$u" "$t/vault-password") >"$t/log" 2>&1 || stop "jenkins.sh a second time"
built=0
push() {  # push <expected result> <description>: commit, push, and wait for the build
  git add -A; git commit -qm "$2"; git push -q "http://$u:$(cat "$t/ci/secrets/admin_password")@gitea:3000/$u/school-servers.git" HEAD:main 2>"$t/log" || stop "git push"
  built=$((built + 1)); local result=""
  for _ in {1..140}; do result=$(api "job/school-servers/$built/api/json?tree=result" | grep -oE 'SUCCESS|FAILURE|ABORTED') && break; sleep 3; done
  api "job/school-servers/$built/consoleText" > "$t/log"; keep "$t/log" "build-$built.txt"
  if [ "$result" = "$1" ]; then echo "ok    build $built, $2: $result"; else echo "WRONG build $built, $2: ${result:-none}"; tail -40 "$t/log" | cut -c1-250; bad=1; fi; }
cd servers || exit 1; cp "$t/Jenkinsfile" .
push FAILURE "Jenkins has no key yet"
printf 'base_more_keys:\n  - "%s"\n' "$(cat "$t/ci/secrets/servers_key.pub")" >> $vars; play - "the key of Jenkins"
push SUCCESS "the first release by Jenkins"; expect 15-2 9 "no bad version yet"
"$here15/visitors.sh" 900 > "$t/visitors" & visitors=$!
version 1.2 $vars; push FAILURE "version 1.2"; expect 15-2 5 "1.2 was stopped"
for a in 11 12; do curl -s http://10.15.0.$a/ | grep -q "Version 1.1" || { echo "WRONG 10.15.0.$a does not show 1.1"; bad=1; }; done
version 1.3 $vars; push SUCCESS "version 1.3"; expect 15-2 10 "correct answer"; expect 15-2 0 "another learner's work" someone-else
kill $visitors; keep "$t/visitors" visitors.txt
if grep -q failed "$t/visitors"; then echo "WRONG some visitors saw an error"; cat "$t/visitors"; bad=1
else echo "ok    no visitor saw an error: $(grep -oE '1\.[0-9]: [0-9]+' "$t/visitors" | awk '{s += $2} END {print s}') pages"; fi
# weaker answers
ansible-vault decrypt group_vars/all/vault.yaml >/dev/null 2>&1; git add -A; git commit -qm "Oh no"; expect 15-2 6 "the secret was committed once"
git reset -q --hard HEAD~1; expect 15-2 10 "everything back"
docker exec door bash -c 'echo "# by hand" >> /etc/nginx/conf.d/door.conf'; expect 15-2 8 "the door was changed by hand"
play - "repaired"; expect 15-2 10 "repaired"
