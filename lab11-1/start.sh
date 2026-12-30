#!/usr/bin/env bash
# Laboratory 11.1: builds the network of Laboratory 10.2 for you, and writes
# your starting files. Usage: ./start.sh <username> <email>
set -euo pipefail
user=${1:?Usage: ./start.sh <username> <email>}
mail=${2:?Usage: ./start.sh <username> <email>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e service ] && { echo "The folder service already exists. Move it away first."; exit 1; }
export AWS_PAGER=""
aws sts get-caller-identity >/dev/null || { echo "You are not signed in."; exit 1; }
old=$(aws ec2 describe-vpcs --query 'Vpcs[].VpcId' --output text \
  --filters Name=tag:Project,Values=fees-desk "Name=tag:Owner,Values=$user")
[ -z "$old" ] || { echo "Your network $old is still there. Run a cleanup.sh first."; exit 1; }
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
code=$(printf 'SCH-%04d' $number)
mkdir service; cp -r "$here/two" service/; cd service
sed -i "s/SCH-0000/$code/" two/web.conf
cat > ids.env <<T
# Your own values. Each new ID is added below, so that nothing is lost.
export AWS_PAGER=""
EMAIL=$mail
NET=10.$((number % 200 + 20))
TAGS="{Key=Project,Value=fees-desk},{Key=Owner,Value=$user}"
LABELS="Key=Project,Value=fees-desk Key=Owner,Value=$user"
T
cat > web.sh <<T
#!/bin/bash
# AWS runs this file as root, once, at the first start of each server.
# It installs nothing: these servers have no way to the internet.
set -eu
url=http://169.254.169.254/latest
token=\$(curl -s -X PUT \$url/api/token \\
  -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
id=\$(curl -s -H "X-aws-ec2-metadata-token: \$token" \$url/meta-data/instance-id)
mkdir -p /srv/web && cd /srv/web
echo ok > health
echo "$code from \$id" > index.html
nohup python3 -m http.server 80 > /var/log/web.log 2>&1 &
T
cat > cpu.json <<'T'
{
  "PredefinedMetricSpecification": {
    "PredefinedMetricType": "ASGAverageCPUUtilization"
  },
  "TargetValue": 50
}
T
# The network: the same commands that you typed in Laboratory 10.2
bash "$here/network.sh" >/dev/null
echo "Ready in the folder service. Your network is 10.$((number % 200 + 20)).0.0/16."
