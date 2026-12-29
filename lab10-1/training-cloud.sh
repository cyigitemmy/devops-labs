#!/usr/bin/env bash
# A small imitation of AWS on your own machine (Moto, free and open source).
# It checks permissions, but there are no real servers behind it.
# Usage: training-cloud.sh start | stop
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
url=http://127.0.0.1:4566
export AWS_PAGER="" no_proxy="127.0.0.1${no_proxy:+,$no_proxy}"
set_key() { aws configure set --profile training "$1" "$2"; }
case ${1:-} in
  start)
    docker rm -f training-cloud >/dev/null 2>&1 || true
    docker run -d --name training-cloud -p 127.0.0.1:4566:5000 \
      -v "$here/amis.json:/amis.json:ro" -e MOTO_AMIS_PATH=/amis.json \
      -e MOTO_IAM_LOAD_MANAGED_POLICIES=true motoserver/moto:5.2.7 >/dev/null
    for _ in {1..30}; do curl -fs -o /dev/null $url/moto-api/ && break; sleep 1; done
    # The first administrator. In real AWS, the sign-up creates it.
    set_key aws_access_key_id first; set_key aws_secret_access_key first
    set_key region eu-north-1; set_key endpoint_url $url
    as_first() { env -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN \
      aws --profile training "$@"; }
    as_first iam create-user --user-name admin >/dev/null
    as_first iam attach-user-policy --user-name admin \
      --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
    read -r id secret < <(as_first iam create-access-key --user-name admin \
      --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
    set_key aws_access_key_id "$id"; set_key aws_secret_access_key "$secret"
    # From now on, every request needs a key and a permission.
    curl -fsS -o /dev/null -X POST -H 'Content-Type: text/plain' -d 0 $url/moto-api/reset-auth
    echo "The training cloud is running. Now type: export AWS_PROFILE=training" ;;
  stop)
    docker rm -f training-cloud >/dev/null
    echo "The training cloud is gone, with everything in it." ;;
  *) echo "Usage: training-cloud.sh start | stop"; exit 1 ;;
esac
