#!/usr/bin/env bash
# Laboratory 15.2: prepares Gitea and Jenkins (Chapter 9) for your servers: a
# repository, a key pair for Jenkins, two credentials and one job. You may run it again.
# Usage, inside the folder ci: jenkins.sh <username> <file with the vault password>
set -euo pipefail
user=${1:?Usage: jenkins.sh <username> <vault password file>}
vault=${2:?Usage: jenkins.sh <username> <vault password file>}
[ -r "$vault" ] || { echo "I cannot read $vault"; exit 1; }
password=$(cat secrets/admin_password); jar=$(mktemp); trap 'rm -f "$jar"' EXIT
gitea() { curl --noproxy gitea -sS -o /dev/null -w '%{http_code}' -u "$user:$password" \
  -H 'Content-Type: application/json' "$@"; }
jenkins() { curl --noproxy jenkins -sS -b "$jar" -c "$jar" -u "admin:$password" "$@"; }

[[ $(gitea -d '{"name": "school-servers", "private": true, "default_branch": "main"}' \
  http://gitea:3000/api/v1/user/repos) =~ ^(201|409)$ ]] || { echo "Gitea does not answer"; exit 1; }
gitea -X PUT -d '{"permission": "read"}' \
  "http://gitea:3000/api/v1/repos/$user/school-servers/collaborators/robot" >/dev/null
[ -f secrets/servers_key ] || ssh-keygen -q -t ed25519 -N '' -C jenkins -f secrets/servers_key

crumb=$(jenkins -f http://jenkins:8088/crumbIssuer/api/json | sed 's/.*"crumb":"\([^"]*\)".*/\1/')
post() { jenkins -o /dev/null -w '%{http_code}' -H "Jenkins-Crumb: $crumb" "$@"; }
store=http://jenkins:8088/credentials/store/system/domain/_
credential() {  # credential <id>: reads its description as XML
  local xml status; xml=$(cat)
  post -X DELETE "$store/credential/$1/config.xml" >/dev/null
  status=$(post -H 'Content-Type: application/xml' --data-binary @- "$store/createCredentials" <<<"$xml")
  [ "$status" = 200 ] || { echo "Jenkins refused the credential $1: HTTP $status"; exit 1; }; }
credential servers-key <<X
<com.cloudbees.jenkins.plugins.sshcredentials.impl.BasicSSHUserPrivateKey>
  <scope>GLOBAL</scope><id>servers-key</id><username>deploy</username>
  <privateKeySource class="com.cloudbees.jenkins.plugins.sshcredentials.impl.BasicSSHUserPrivateKey\$DirectEntryPrivateKeySource">
    <privateKey>$(cat secrets/servers_key)</privateKey></privateKeySource>
</com.cloudbees.jenkins.plugins.sshcredentials.impl.BasicSSHUserPrivateKey>
X
credential vault-password <<X
<org.jenkinsci.plugins.plaincredentials.impl.FileCredentialsImpl>
  <scope>GLOBAL</scope><id>vault-password</id><fileName>vault-password</fileName>
  <secretBytes>$(base64 -w0 "$vault")</secretBytes>
</org.jenkinsci.plugins.plaincredentials.impl.FileCredentialsImpl>
X
[ "$(post http://jenkins:8088/job/school-servers/api/json)" = 200 ] ||
  post -H 'Content-Type: application/xml' --data-binary @- "http://jenkins:8088/createItem?name=school-servers" >/dev/null <<X
<flow-definition plugin="workflow-job">
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition" plugin="workflow-cps">
    <scm class="hudson.plugins.git.GitSCM" plugin="git"><configVersion>2</configVersion>
      <userRemoteConfigs><hudson.plugins.git.UserRemoteConfig>
        <url>http://gitea:3000/$user/school-servers.git</url><credentialsId>gitea-robot</credentialsId>
      </hudson.plugins.git.UserRemoteConfig></userRemoteConfigs>
      <branches><hudson.plugins.git.BranchSpec><name>*/main</name></hudson.plugins.git.BranchSpec></branches>
    </scm><scriptPath>Jenkinsfile</scriptPath><lightweight>true</lightweight>
  </definition>
  <triggers><hudson.triggers.SCMTrigger><spec>* * * * *</spec></hudson.triggers.SCMTrigger></triggers>
</flow-definition>
X
echo "Repository:  http://gitea:3000/$user/school-servers"
echo "Job:         http://jenkins:8088/job/school-servers"
echo "Public key of Jenkins, for your servers:"; cat secrets/servers_key.pub
