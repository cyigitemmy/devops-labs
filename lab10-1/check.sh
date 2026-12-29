#!/usr/bin/env bash
# Laboratory 10.1: checks the budget, the bucket and the two roles. It changes
# nothing. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
export AWS_PAGER=""
here=$(cd "$(dirname "$0")" && pwd)
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf '%04d' $((number % 10000)))
account=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) ||
  { echo "You are not signed in to a cloud."; exit 2; }
bucket=fees-receipts-$code-$account; score=0

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
quiet() { "$@" 2>/dev/null; }

alarm() {
  local name limit; while read -r name limit; do
    [ "${limit%.*}" -le 10 ] 2>/dev/null || continue
    local rule; rule=$(quiet aws budgets describe-notifications-for-budget --output text \
      --account-id "$account" --budget-name "$name" --query 'Notifications[0].Threshold')
    [[ $rule == [0-9]* ]] && return 0
  done < <(quiet aws budgets describe-budgets --account-id "$account" --output text \
    --query 'Budgets[?TimeUnit==`MONTHLY`].[BudgetName,BudgetLimit.Amount]')
  return 1; }
exists() { quiet aws s3api head-bucket --bucket "$bucket" >/dev/null; }
closed() { [ "$(quiet aws s3api get-public-access-block --bucket "$bucket" --output text --query \
  'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' |
  tr '\t' ' ')" = "True True True True" ]; }
versions() { [ "$(quiet aws s3api get-bucket-versioning --bucket "$bucket" --query Status --output text)" = Enabled ]; }
rights() { quiet python3 "$here/rights.py" "$1" "$bucket"; }
trusted() { local r who; for r in fees-reader fees-publisher; do
    who=$(quiet aws iam get-role --role-name $r --output text \
      --query 'Role.AssumeRolePolicyDocument.Statement[].Principal[].*')
    [[ $who == *":$account:"* && $who != *'*'* ]] || return 1
  done; }
live() {
  [[ $(quiet "$here/as.sh" fees-reader aws s3 cp "s3://$bucket/receipts/RCT-000001.txt" -) == Receipt* ]] &&
  [[ $(quiet aws s3 cp "s3://$bucket/staff/salaries.csv" -) == name* ]] &&
  [ -z "$(quiet "$here/as.sh" fees-reader aws s3 cp "s3://$bucket/staff/salaries.csv" -)" ]; }

others=$(quiet aws s3api list-buckets --query 'Buckets[].Name' --output text)
if ! exists && [[ $others == *fees-receipts-* ]]; then
  echo "This account holds the work of another username, or a wrong bucket name."
  echo "Score 0/10   $user   $(date +%F)"; exit 1
fi
check 1 "a monthly budget warns you by e-mail"                 alarm
check 1 "the bucket $bucket exists"     exists
check 1 "the bucket is closed to the public"                   closed
check 1 "the bucket keeps old versions"                        versions
check 2 "fees-reader may read receipts, and nothing else"      rights reader
check 2 "fees-publisher may add receipts, and nothing else"    rights publisher
check 1 "only your own account may take the two roles"         trusted
check 1 "tried: the reader sees a receipt, but no salaries"    live

if [[ $(aws configure get endpoint_url) != *127.0.0.1* ]]; then  # a real account
  read -r keys mfa < <(quiet aws iam get-account-summary --output text \
    --query 'SummaryMap.[AccountAccessKeysPresent,AccountMFAEnabled]')
  [ "${keys:-0}" = 0 ] || echo "WARNING: your root user has an access key. Delete it."
  [ "${mfa:-1}" = 1 ]  || echo "WARNING: your root user has no MFA, or your account has none."
fi
echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
