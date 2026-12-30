#!/usr/bin/env bash
# Author's test of Laboratory 14.2 in the training cloud. Needs Docker, the AWS CLI
# version 2, the internet and the free port 4566. It never touches a real account.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; t=$(mktemp -d)
export HOME=$t AWS_PROFILE=training AWS_PAGER="" no_proxy=127.0.0.1,localhost CHECKPOINT_DISABLE=1 TF_CLI_ARGS=-no-color
unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_REGION AWS_DEFAULT_REGION
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab14-1/tools.sh" || exit 1; fi
finish() { "$labs/lab10-1/training-cloud.sh" stop >/dev/null; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -40 "$t/log"; bad=1; finish; }
keep() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
expect() {  # expect <score> <description> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check-$1.txt"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
says() {  # says <text> <description> <command>
  "${@:3}" >"$t/answer" 2>&1
  if grep -qF -- "$1" "$t/answer"; then echo "ok    $2: $1"; keep "$t/answer" "${2// /-}.txt"
  else echo "WRONG $2: no '$1'"; tail -20 "$t/answer"; bad=1; fi; }
apply() { terraform apply -auto-approve -input=false >"$t/log" 2>&1 || stop "apply"; }
group() { aws ec2 describe-security-groups --filters "Name=group-name,Values=$1" --query 'SecurityGroups[0].GroupId' --output text; }
open_door() { aws ec2 authorize-security-group-ingress --group-id "$(group fees-web)" --protocol tcp --port 22 --cidr 0.0.0.0/0 >/dev/null; }

"$labs/lab10-1/training-cloud.sh" start >/dev/null || exit 1; mkdir "$t/work"; cd "$t/work" || exit 1
ssh-keygen -q -t ed25519 -N '' -f "$t/key"; "$here/start.sh" $u "$t/key.pub" || stop "start.sh"; cd aws || exit 1
expect 0 "nothing made"; bucket=fees-state-3559-123456789012
"$here/solution/bucket.sh" $bucket eu-north-1 $u >/dev/null || stop "bucket"
cp "$here"/solution/network/*.tf .; sed -i '/^# A rule that somebody adds/,$d' doors.tf
terraform fmt -check >/dev/null || { echo "WRONG fmt"; terraform fmt -diff; bad=1; }
terraform init -input=false -backend-config=backend.hcl >"$t/log" 2>&1 || stop "init"; terraform validate >"$t/log" || stop "validate"
says "Plan: 19 to add, 0 to change, 0 to destroy." "first plan" terraform plan -input=false
apply; says "No changes." "second plan" terraform plan -input=false; expect 9 "nobody watches the doors"
# a door opened by hand
open_door; says "No changes." "a door that Terraform does not see" terraform plan -input=false; expect 5 "SSH is open to the world"
cp "$here/solution/network/doors.tf" .; apply; keep "$t/log" guard.txt; apply; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
open_door; says "Plan: 0 to add, 1 to change, 0 to destroy." "a door that Terraform sees" terraform plan -input=false
expect 4 "the door is open again"; apply; expect 10 "Terraform has closed it"
# two people, and a lock that is left behind
(sleep 60 | terraform apply -var admin_ip=203.0.113.9 >/dev/null 2>&1 &); sleep 9
says "Error acquiring the state lock" "two at the same time" terraform plan -input=false
pkill -9 -f "terraform apply -var admin_ip=203.0.113.9"; sleep 1
says "Error acquiring the state lock" "a lock left behind" terraform plan -input=false
id=$(awk '/ID: +[0-9a-f]+-/ {print $NF; exit}' "$t/answer"); says "successfully unlocked" "unlocked" terraform force-unlock -force "$id"
# a plan in a file is applied exactly, and only once
terraform plan -input=false -out=new.tfplan -var admin_ip=203.0.113.9 >"$t/log" 2>&1 || stop "plan -out"
says "1 changed" "a saved plan" terraform apply -input=false new.tfplan
says "Saved plan is stale" "the same plan again" terraform apply -input=false new.tfplan; apply
expect 10 "back"; n=$(aws s3api list-object-versions --bucket $bucket --query 'Versions[].[Key]' --output text | grep -c 'tfstate$')
if [ "$n" -ge 4 ]; then echo "ok    old versions of the state are kept"; else echo "WRONG $n versions"; bad=1; fi
# weaker answers
aws s3api put-bucket-versioning --bucket $bucket --versioning-configuration Status=Suspended; expect 9 "no old versions"
aws s3api put-bucket-versioning --bucket $bucket --versioning-configuration Status=Enabled
sed -i 's/use_lockfile = true/use_lockfile = false/' versions.tf; terraform init -reconfigure -backend-config=backend.hcl >/dev/null; expect 9 "no lock"
sed -i 's/use_lockfile = false/use_lockfile = true/' versions.tf; terraform init -reconfigure -backend-config=backend.hcl >/dev/null
sed -i 's/map_public_ip_on_launch = each.value.public/map_public_ip_on_launch = true/' network.tf; expect 8 "description and cloud differ"
cp "$here/solution/network/network.tf" .; expect 10 "everything back"
if "$here/check.sh" $u clean >/dev/null 2>&1; then echo "WRONG 'clean' saw nothing"; bad=1; fi
aws ec2 create-vpc --cidr-block 10.99.0.0/16 >/dev/null
echo no | "$here/cleanup.sh" $u >/dev/null 2>&1 && { echo "WRONG cleanup did not stop"; bad=1; }
expect 10 "cleanup was refused"
echo yes | "$here/cleanup.sh" $u >"$t/log" 2>&1; tail -n 2 "$t/log"; keep "$t/log" clean.txt
grep -q "the bucket is gone" "$t/log" || { echo "WRONG cleanup"; tail -20 "$t/log"; bad=1; }
[ "$(aws ec2 describe-vpcs --query "length(Vpcs[?CidrBlock=='10.99.0.0/16'])")" = 1 ] || { echo "WRONG cleanup deleted too much"; bad=1; }
finish
