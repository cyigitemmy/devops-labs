#!/usr/bin/env bash
# Takes a role for one command, with keys that are valid for 15 minutes.
# Usage: as.sh <role> <command...>
set -euo pipefail
role=${1:?Usage: as.sh <role> <command...>}; shift
account=$(aws sts get-caller-identity --query Account --output text)
read -r id secret token < <(aws sts assume-role --duration-seconds 900 \
  --role-arn "arn:aws:iam::$account:role/$role" --role-session-name lab \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
[ -n "$id" ] || exit 1
export AWS_ACCESS_KEY_ID=$id AWS_SECRET_ACCESS_KEY=$secret AWS_SESSION_TOKEN=$token
exec "$@"
