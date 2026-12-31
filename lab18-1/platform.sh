#!/usr/bin/env bash
# Laboratory 18.1: builds the platform as it was at the end of Laboratory 9.2, if you no
# longer have it: Jenkins, Gitea, the agent, and Fees Desk with its first release.
# Usage, in your work folder: ../lab18-1/platform.sh <username>
set -euo pipefail
user=${1:?Usage: ./platform.sh <username>}
labs=$(cd "$(dirname "$0")/.." && pwd)
export no_proxy=gitea,jenkins,127.0.0.1,localhost
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
docker start registry >/dev/null 2>&1 || docker run -d --name registry \
  -p 127.0.0.1:5000:5000 -v registry-data:/var/lib/registry registry:3 >/dev/null
"$labs/lab09-1/start.sh" "$user"; cd ci
"$labs/lab09-1/solution/agent.sh"
cat "$labs/lab09-2/solution/gitea-server.yaml" >> jenkins/jenkins.yaml
[ -z "${JENKINS_IMAGE:-}" ] || printf 'FROM %s\nCOPY jenkins.yaml /usr/share/jenkins/jenkins.yaml\n' \
  "$JENKINS_IMAGE" > jenkins/Dockerfile
docker compose up -d --build --quiet-pull >/dev/null 2>&1
echo "Jenkins and Gitea are starting. This takes a minute or two."
"$labs/lab09-1/gitea-setup.sh" "$user"
password=$(cat secrets/admin_password)
for _ in {1..80}; do curl -fsS -u "admin:$password" 'http://jenkins:8088/computer/lab-vm/api/json?tree=offline' 2>/dev/null |
  grep -q '"offline":false' && break; sleep 3; done
cd fees-desk; cp -r "$labs/lab09-2/app/." .
sed "s/SCH-0000/$code/" "$labs/lab09-2/solution/Jenkinsfile" > Jenkinsfile
git config user.name "$user"; git config user.email "$user@example.com"
git add -A; git commit -q -m "Fees Desk with its pipeline of Laboratory 9.2"
git config credential.helper "store --file $PWD/../secrets/git"
echo "http://$user:$password@gitea%3a3000" > ../secrets/git; chmod 600 ../secrets/git
git remote add origin "http://gitea:3000/$user/fees-desk.git"
git push -q -u origin main
cd ..; "$labs/lab09-1/solution/job.sh" "$user" >/dev/null
"$labs/lab09-2/solution/job.sh" "$user"
echo "Ready in the folder ci. Your school code is $code."
