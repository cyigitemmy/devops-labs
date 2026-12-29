#!/usr/bin/env bash
# Model answer: all commands of the laboratory. Run it inside the folder cloud.
set -euo pipefail
export AWS_PAGER=""
. ./names.env
aws budgets create-budget --account-id "$ACCOUNT" --budget file://budget.json \
  --notifications-with-subscribers file://alarm.json

aws s3 mb "s3://$BUCKET"
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration "BlockPublicAcls=true,\
IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3 cp data/RCT-000001.txt "s3://$BUCKET/receipts/"
aws s3 cp data/salaries.csv "s3://$BUCKET/staff/"

for role in reader publisher; do
  aws iam create-role --role-name "fees-$role" \
    --assume-role-policy-document file://trust.json
  aws iam put-role-policy --role-name "fees-$role" --policy-name "fees-$role" \
    --policy-document "file://$role.json"
done
