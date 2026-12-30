#!/usr/bin/env bash
# Makes the bucket for the state. It must exist before Terraform can use it.
# Usage: ./bucket.sh <bucket> <region> <username>
set -euo pipefail
bucket=$1; region=$2; export AWS_PAGER=""
aws s3api create-bucket --bucket "$bucket" --region "$region" \
  --create-bucket-configuration LocationConstraint="$region"
aws s3api put-bucket-versioning --bucket "$bucket" \
  --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$bucket" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,BlockPublicPolicy=true,\
IgnorePublicAcls=true,RestrictPublicBuckets=true"
aws s3api put-bucket-tagging --bucket "$bucket" \
  --tagging "TagSet=[{Key=Project,Value=fees-desk},{Key=Owner,Value=$3}]"
