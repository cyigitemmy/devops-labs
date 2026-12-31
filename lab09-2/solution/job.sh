#!/usr/bin/env bash
# Author's model answer for Laboratory 9.2: the steps that the book does in the
# browser. Usage, inside the folder ci: job.sh <username>
set -euo pipefail
user=$1; url=http://jenkins:8088; jar=$(mktemp); trap 'rm -f "$jar"' EXIT
password=$(cat secrets/admin_password); api=http://gitea:3000/api/v1/repos/$user/fees-desk
ask() { curl --noproxy jenkins -fsS -b "$jar" -c "$jar" -u "admin:$password" "$@"; }
gitea() { curl --noproxy gitea -fsS -o /dev/null -u "$user:$password" -H 'Content-Type: application/json' "$@"; }
crumb=$(ask "$url/crumbIssuer/api/json" | sed 's/.*"crumb":"\([^"]*\)".*/\1/')
post() { ask -H "Jenkins-Crumb: $crumb" -H 'Content-Type: application/xml' "$@"; }
gitea -X PUT -d '{"permission": "write"}' "$api/collaborators/robot"
gitea -d '{"type": "gitea", "active": true, "events": ["push", "pull_request"],
  "config": {"url": "http://jenkins:8088/gitea-webhook/post", "content_type": "json"}}' "$api/hooks"
gitea -d '{"rule_name": "main", "enable_push": false, "enable_status_check": true,
  "status_check_contexts": ["*/pr-main"]}' "$api/branch_protections"
post -X POST "$url/job/fees-desk/disable" 2>/dev/null || true   # the job of Laboratory 9.1, if it is there
post --data-binary @- "$url/createItem?name=fees" <<X
<org.jenkinsci.plugins.workflow.multibranch.WorkflowMultiBranchProject plugin="workflow-multibranch">
  <sources class="jenkins.branch.MultiBranchProject\$BranchSourceList" plugin="branch-api"><data><jenkins.branch.BranchSource>
    <source class="org.jenkinsci.plugin.gitea.GiteaSCMSource" plugin="gitea">
      <id>fees-desk</id><serverUrl>http://gitea:3000</serverUrl>
      <repoOwner>$user</repoOwner><repository>fees-desk</repository><credentialsId>gitea-robot</credentialsId>
      <traits>
        <org.jenkinsci.plugin.gitea.BranchDiscoveryTrait><strategyId>1</strategyId></org.jenkinsci.plugin.gitea.BranchDiscoveryTrait>
        <org.jenkinsci.plugin.gitea.OriginPullRequestDiscoveryTrait><strategyId>1</strategyId></org.jenkinsci.plugin.gitea.OriginPullRequestDiscoveryTrait>
      </traits>
    </source></jenkins.branch.BranchSource></data></sources>
  <factory class="org.jenkinsci.plugins.workflow.multibranch.WorkflowBranchProjectFactory"><scriptPath>Jenkinsfile</scriptPath></factory>
</org.jenkinsci.plugins.workflow.multibranch.WorkflowMultiBranchProject>
X
