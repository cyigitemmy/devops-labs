#!/usr/bin/env bash
# Laboratory 14.2: removes the network with Terraform, and then the bucket of the state.
# Run it in the folder aws. Usage: ./cleanup.sh <username>
set -euo pipefail
user=${1:?Usage: ./cleanup.sh <username>}
here=$(cd "$(dirname "$0")" && pwd); export AWS_PAGER=""
terraform destroy                       # shows the plan, and asks you
[ -z "$(terraform state list)" ] || { echo "Something is still in the state. I stop here."; exit 1; }
bucket=$(sed -n 's/^bucket *= *"\(.*\)"$/\1/p' backend.hcl)
case $bucket in fees-state-*) ;; *) echo "This is not the bucket of this laboratory: $bucket"; exit 1 ;; esac
for kind in Versions DeleteMarkers; do
  aws s3api list-object-versions --bucket "$bucket" --output text \
    --query "${kind}[].[Key,VersionId]" | while read -r key version; do
    [ "$key" = None ] || aws s3api delete-object --bucket "$bucket" --key "$key" --version-id "$version" >/dev/null
  done
done
aws s3api delete-bucket --bucket "$bucket"; echo "deleted $bucket"
"$here/check.sh" "$user" clean
