#!/usr/bin/env bash
# Author's test of Laboratory 10.2 in the training cloud. Needs Docker, the AWS
# CLI version 2 and the free port 4566. It never touches a real account.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); u=ada-dev; bad=0
t=$(mktemp -d); export HOME=$t AWS_PROFILE=training AWS_PAGER="" no_proxy=127.0.0.1 MY_IP=203.0.113.7
unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
work=$t/work; mkdir "$work"; cd "$work" || exit 1
ssh-keygen -q -t ed25519 -N '' -f "$t/key"
expect() { local out got; out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
begin() { "$here/../lab10-1/training-cloud.sh" start >/dev/null || exit 1; rm -rf network
  "$here/start.sh" $u >/dev/null; }
redo() {  # redo [sed command]: the model answer, or a weaker one
  sed "${1:-}" "$here/solution/create.sh" > "$t/create.sh"
  (cd network && bash "$t/create.sh" "$t/key.pub") >"$t/log" 2>&1 || { tail "$t/log"; bad=1; }; }

begin; expect 0 "nothing done"
redo; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
if "$here/check.sh" $u clean >/dev/null 2>&1; then echo "WRONG 'clean' saw nothing"; bad=1; fi
begin; redo 's/--subnet-id $PUBLIC_B/--subnet-id $PRIVATE_A/'; expect 8 "the database subnet leads to the internet"
begin; redo 's#"$MY_IP/32"#0.0.0.0/0#'; expect 9 "SSH is open to the world"
begin; redo 's/--source-group $WEB/--cidr 0.0.0.0\/0/'; expect 9 "the database is open to the world"
begin; redo 's/private-b 12 $ZONE_B/private-b 12 $ZONE_A/'; expect 8 "both private subnets in one zone"
begin; redo 's/HttpTokens=required/HttpTokens=optional/; s/Encrypted=true/Encrypted=false/'; expect 8 "old metadata service, open disks"
begin; redo 's/--no-associate-public-ip-address/--associate-public-ip-address/'; expect 9 "the database server has a public address"
begin; redo; aws ec2 create-vpc --cidr-block 10.99.0.0/16 >/dev/null; . network/ids.env
aws ec2 create-vpc-endpoint --vpc-id "$VPC" --vpc-endpoint-type Gateway --route-table-ids "$ROUTES" \
  --service-name com.amazonaws.eu-north-1.s3 >/dev/null
aws ec2 create-vpc-endpoint --vpc-id "$VPC" --service-name com.amazonaws.eu-north-1.s3 >/dev/null
echo no | "$here/cleanup.sh" $u >/dev/null && { echo "WRONG cleanup did not stop"; bad=1; }
echo yes | "$here/cleanup.sh" $u >"$t/log" 2>&1 && grep -q "deleted vpce-" "$t/log" &&
  echo "ok    everything is removed" || { echo "WRONG cleanup"; cat "$t/log"; bad=1; }
[ "$(aws ec2 describe-vpcs --query "length(Vpcs[?CidrBlock=='10.99.0.0/16'])")" = 1 ] &&
  echo "ok    a network of somebody else is still there" || { echo "WRONG cleanup deleted too much"; bad=1; }

if [ -n "${GITHUB_ACTIONS:-}" ]; then  # the start script of the web server, in a real Ubuntu
  docker run -d --name try-web -p 127.0.0.1:8081:80 -v "$work/network/web.sh:/web.sh:ro" \
    ubuntu:24.04 bash -c 'bash /web.sh && nginx -g "daemon off;"' >/dev/null
  for _ in {1..40}; do page=$(curl -fs http://127.0.0.1:8081/) && break; sleep 3; done
  if [[ ${page:-} == *SCH-3559* ]]; then echo "ok    web.sh works in Ubuntu 24.04"
  else echo "WRONG web.sh"; docker logs try-web 2>&1 | tail -5; bad=1; fi
  docker rm -f try-web >/dev/null
fi
"$here/../lab10-1/training-cloud.sh" stop; rm -rf "$t"; exit "$bad"
