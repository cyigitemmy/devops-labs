#!/usr/bin/env bash
# Author's test of Laboratory 11.1 in the training cloud. Needs Docker, the AWS
# CLI version 2 and the free ports 4566 and 8092. It never touches a real account.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); u=ada-dev; bad=0
t=$(mktemp -d); chmod 755 "$t"; export HOME=$t AWS_PROFILE=training AWS_PAGER="" no_proxy=127.0.0.1
unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
work=$t/work; mkdir "$work"; cd "$work" || exit 1
expect() { local out got; out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
begin() { "$here/../lab10-1/training-cloud.sh" start >/dev/null || exit 1; rm -rf service
  "$here/start.sh" $u ada@example.com >/dev/null; }
redo() {  # redo [sed command]: the model answer, or a weaker one
  sed "${1:-}" "$here/solution/create.sh" > "$t/create.sh"
  (cd service && bash "$t/create.sh") >"$t/log" 2>&1 || { tail "$t/log"; bad=1; }; }
two() { docker compose -f "$work/service/two/compose.yaml" "$@" 2>/dev/null; }

begin; expect 0 "only the network"
"$here/start.sh" $u a@example.com >/dev/null && { echo "WRONG start.sh begins twice"; bad=1; }
redo; expect 9 "no local pair yet"
two up -d --wait; expect 9 "both local servers are running"
"$here/ask.sh" http://127.0.0.1:8092/ 12 > "$t/asked" & sleep 4; two stop -t 1 web-1; wait $!
if ! grep -q "NO ANSWER" "$t/asked" && [ "$(wc -l < "$t/asked")" = 2 ]; then echo "ok    no answer was lost"; else echo "WRONG answers"; cat "$t/asked"; bad=1; fi
expect 10 "correct answer"; expect 0 "another learner's work" someone-else
begin; redo '/^# Part 7/,$d'; two up -d --wait; two stop web-2; expect 9 "no server was ended"
begin; redo 's/$PRIVATE_A,$PRIVATE_B/$PUBLIC_A,$PUBLIC_B/'; expect 8 "the servers stand in public subnets"
begin; redo 's/--source-group $DOOR/--cidr 0.0.0.0\/0/'; expect 9 "everybody reaches the servers"
begin; redo 's/ELB --health/EC2 --health/'; expect 8 "the group does not ask the balancer"
begin; redo 's/"HttpTokens": "required"/"HttpTokens": "optional"/'; expect 9 "old metadata service"
begin; redo 's/--min-size 2 --desired-capacity 2/--min-size 1 --desired-capacity 2/'; expect 8 "one server is enough for the group"
begin; redo '/^aws sns subscribe/,/EMAIL$/d'; expect 9 "nobody receives the alarm"
two down
begin; redo; aws ec2 create-vpc --cidr-block 10.99.0.0/16 >/dev/null
echo no | "$here/cleanup.sh" $u >/dev/null && { echo "WRONG cleanup did not stop"; bad=1; }
echo yes | "$here/cleanup.sh" $u >"$t/log" 2>&1 && echo "ok    everything is removed" || { echo "WRONG cleanup"; cat "$t/log"; bad=1; }
[ "$(aws ec2 describe-vpcs --query "length(Vpcs[?CidrBlock=='10.99.0.0/16'])")" = 1 ] &&
  echo "ok    a network of somebody else is still there" || { echo "WRONG cleanup deleted too much"; bad=1; }
expect 0 "after the cleanup"
"$here/../lab10-1/training-cloud.sh" stop; rm -rf "$t"; exit "$bad"
