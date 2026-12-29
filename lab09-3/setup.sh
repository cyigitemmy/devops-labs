#!/usr/bin/env bash
# Laboratory 9.3: prepares SonarQube through its API: a new admin password, two
# projects, a quality gate, a token for Jenkins and the answer to Jenkins.
# Run it inside the folder ci.
set -euo pipefail
api=http://127.0.0.1:9000/api; word="Aa1!$(cat secrets/admin_password)"
call() { curl --noproxy 127.0.0.1 -fsS -u "admin:$word" -X POST "$api/$1" "${@:2}"; }

get()  { curl --noproxy 127.0.0.1 -fsS -u "admin:$word" "$api/$1"; }
has()  { get "$1" | grep -qF "$2"; }

[ ! -s secrets/sonar_token ] || { echo "Already done: secrets/sonar_token exists."; exit; }
if ! has authentication/validate '"valid":true'; then
  curl --noproxy 127.0.0.1 -fsS -u admin:admin -X POST "$api/users/change_password" \
    -d login=admin -d previousPassword=admin --data-urlencode "password=$word"
fi
echo "admin: the password is Aa1! followed by secrets/admin_password"

if ! has qualitygates/list '"name":"fees"'; then
  call qualitygates/create -d name=fees >/dev/null
  # A new gate comes with standard conditions. We replace them by three of ours.
  for old in $(get 'qualitygates/show?name=fees' | python3 -c 'import json, sys
for c in json.load(sys.stdin).get("conditions", []): print(c["id"])'); do
    call qualitygates/delete_condition -d "id=$old"
  done
  rule() { call qualitygates/create_condition -d gateName=fees \
    -d "metric=$1" -d "op=$2" -d "error=$3" >/dev/null; }
  rule coverage LT 80
  rule software_quality_reliability_rating GT 1
  rule software_quality_security_rating GT 1
fi
echo "quality gate fees: coverage 80 % or more, reliability A, security A"

for project in fees-desk fees-desk-pr; do
  has "projects/search?projects=$project" "\"key\":\"$project\"" ||
    call projects/create -d "project=$project" -d "name=$project" >/dev/null
  call qualitygates/select -d gateName=fees -d "projectKey=$project"
done

# SonarQube refuses to call private addresses. Allow only the network of ci.
network=$(docker network inspect ci_default -f '{{(index .IPAM.Config 0).Subnet}}')
call settings/set -d key=sonar.validateWebhooks.allowedAddresses -d "values=$network"
has webhooks/list '"name":"jenkins"' || call webhooks/create -d name=jenkins \
  -d url=http://jenkins:8088/sonarqube-webhook/ >/dev/null
call user_tokens/generate -d name=jenkins -d type=GLOBAL_ANALYSIS_TOKEN |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["token"], end="")' > secrets/sonar_token
echo "projects, webhook and token are ready"
