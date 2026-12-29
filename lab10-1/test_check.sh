#!/usr/bin/env bash
# Author's test of Laboratory 10.1 in the training cloud. Needs Docker, the AWS
# CLI version 2 and the free port 4566. It never touches a real account.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); u=ada-dev; bad=0
t=$(mktemp -d); export HOME=$t AWS_PROFILE=training AWS_PAGER="" no_proxy=127.0.0.1
unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
work=$t/work; mkdir "$work"; cd "$work" || exit 1
expect() { local out got; out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
fresh() { "$here/training-cloud.sh" start >/dev/null || exit 1; rm -rf cloud
  "$here/start.sh" $u ada@example.com >/dev/null || exit 1; . cloud/names.env
  local r; for r in reader publisher; do sed "s/BUCKET/$BUCKET/" "$here/solution/$r.json" > cloud/$r.json; done; }
redo() { (cd cloud && "$here/solution/create.sh") >"$t/log" 2>&1 || { tail "$t/log"; bad=1; }; }
policy() { sed -i "$2" "cloud/$1.json"; aws iam put-role-policy --role-name "fees-$1" \
  --policy-name "fees-$1" --policy-document "file://cloud/$1.json"; }

fresh; expect 0 "nothing done"
redo; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
policy reader 's/s3:GetObject/s3:*/'; expect 8 "the reader may do everything with receipts"
fresh; redo; policy reader 's#/receipts/\*#/*#'; expect 7 "the reader sees the salaries"
fresh; redo; policy reader 's#/receipts/\*##'; expect 7 "the /* is missing (the planted fault)"
fresh; redo; policy publisher 's/"s3:PutObject"/["s3:PutObject", "s3:DeleteObject"]/'; expect 8 "the publisher may delete"
fresh; redo; aws iam attach-role-policy --role-name fees-publisher --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
expect 8 "the publisher is an administrator"
fresh; redo; aws iam update-assume-role-policy --role-name fees-publisher --policy-document \
  '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"*"},"Action":"sts:AssumeRole"}]}'
expect 9 "the whole world may take the role"
fresh; redo; aws s3api delete-public-access-block --bucket "$BUCKET"; aws s3api put-bucket-versioning \
  --bucket "$BUCKET" --versioning-configuration Status=Suspended; expect 8 "bucket open, no versions"
fresh; redo; aws s3 cp cloud/data/RCT-000001.txt "s3://$BUCKET/receipts/" >/dev/null
aws s3 rm "s3://$BUCKET/staff/salaries.csv" >/dev/null
echo no | "$here/cleanup.sh" $u >/dev/null && { echo "WRONG cleanup did not stop"; bad=1; }
echo 3559 | "$here/cleanup.sh" $u >"$t/log" 2>&1 || { cat "$t/log"; bad=1; }
expect 1 "after the cleanup, only the budget stays"
if aws iam get-role --role-name fees-reader >/dev/null 2>&1; then echo "WRONG the role still exists"; bad=1; fi
"$here/training-cloud.sh" stop; rm -rf "$t"; exit "$bad"
