#!/usr/bin/env bash
# Removes what Laboratory 10.1 created. It asks first. Usage: ./cleanup.sh <username>
set -euo pipefail
user=${1:?Usage: ./cleanup.sh <username>}
export AWS_PAGER=""
code=$(printf '%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
account=$(aws sts get-caller-identity --query Account --output text)
bucket=fees-receipts-$code-$account
echo "This deletes, in account $account, for ever:"
echo "  the bucket $bucket with all files and old versions"
echo "  the roles fees-reader and fees-publisher"
echo "The budget stays, because it protects you and is free."
read -r -p "Type the four digits of your bucket, $code, to go on: " answer
[ "$answer" = "$code" ] || { echo "Nothing was deleted."; exit 1; }
if aws s3api head-bucket --bucket "$bucket" >/dev/null 2>&1; then
  for list in Versions DeleteMarkers; do  # in a versioned bucket, both must go
    aws s3api list-object-versions --bucket "$bucket" --output text \
      --query "${list}[].[Key,VersionId]" | while read -r key version; do
        [ "$key" = None ] || aws s3api delete-object --bucket "$bucket" \
          --key "$key" --version-id "$version" >/dev/null; done
  done
  aws s3 rb "s3://$bucket"
fi
for role in fees-reader fees-publisher; do
  aws iam get-role --role-name $role >/dev/null 2>&1 || continue
  for policy in $(aws iam list-role-policies --role-name $role --query 'PolicyNames[]' --output text); do
    aws iam delete-role-policy --role-name $role --policy-name "$policy"; done
  aws iam delete-role --role-name $role; echo "deleted role $role"
done
