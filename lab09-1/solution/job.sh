#!/usr/bin/env bash
# Author's model answer: does through the API what the book does in the browser.
# Usage, inside the folder ci: job.sh <username>, or, to press "Build Now":
# job.sh <username> build <job>
set -euo pipefail
user=$1; url=http://jenkins:8088; jar=$(mktemp); trap 'rm -f "$jar"' EXIT
ask() { curl --noproxy jenkins -fsS -b "$jar" -c "$jar" -u "admin:$(cat secrets/admin_password)" "$@"; }
crumb=$(ask "$url/crumbIssuer/api/json" | sed 's/.*"crumb":"\([^"]*\)".*/\1/')
post() { ask -H "Jenkins-Crumb: $crumb" -H 'Content-Type: application/xml' "$@"; }
[ "${2:-}" != build ] || { post -X POST "$url/job/$3/build"; exit; }
post --data-binary @- "$url/createItem?name=fees-desk" <<X
<flow-definition plugin="workflow-job">
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition" plugin="workflow-cps">
    <scm class="hudson.plugins.git.GitSCM" plugin="git">
      <configVersion>2</configVersion>
      <userRemoteConfigs><hudson.plugins.git.UserRemoteConfig>
        <url>http://gitea:3000/$user/fees-desk.git</url><credentialsId>gitea-robot</credentialsId>
      </hudson.plugins.git.UserRemoteConfig></userRemoteConfigs>
      <branches><hudson.plugins.git.BranchSpec><name>*/main</name></hudson.plugins.git.BranchSpec></branches>
    </scm>
    <scriptPath>Jenkinsfile</scriptPath><lightweight>true</lightweight>
  </definition>
  <triggers><hudson.triggers.SCMTrigger><spec>${POLL:-H/2 * * * *}</spec></hudson.triggers.SCMTrigger></triggers>
</flow-definition>
X
post -X POST "$url/job/fees-desk/build"
