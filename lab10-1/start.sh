#!/usr/bin/env bash
# Laboratory 10.1: writes your starting files for the cloud you are signed in to.
# Usage: ./start.sh <username> <email>
set -euo pipefail
user=${1:?Usage: ./start.sh <username> <email>}
mail=${2:?Usage: ./start.sh <username> <email>}
[ -e cloud ] && { echo "The folder cloud already exists. Move it away first."; exit 1; }
export AWS_PAGER=""
read -r account me < <(aws sts get-caller-identity --query '[Account,Arn]' --output text) ||
  { echo "You are not signed in. Do Part 2 first."; exit 1; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf '%04d' $((number % 10000)))
mkdir cloud; cd cloud
cat > names.env <<T
ACCOUNT=$account
BUCKET=fees-receipts-$code-$account
T
# Who may take the two roles? In the training cloud, only its user admin.
# In real AWS, the account itself: then the permissions of each user decide.
case $me in
  *:user/admin) who=$me ;;
  *)            who="arn:aws:iam::$account:root" ;;
esac
cat > trust.json <<T
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": "$who" },
    "Action": "sts:AssumeRole"
  }]
}
T
cat > budget.json <<T
{
  "BudgetName": "monthly-alarm",
  "BudgetType": "COST",
  "TimeUnit": "MONTHLY",
  "BudgetLimit": { "Amount": "5", "Unit": "USD" }
}
T
cat > alarm.json <<T
[{
  "Notification": {
    "NotificationType": "ACTUAL",
    "ComparisonOperator": "GREATER_THAN",
    "Threshold": 50
  },
  "Subscribers": [{ "SubscriptionType": "EMAIL", "Address": "$mail" }]
}]
T
mkdir data
echo "Receipt RCT-000001 for Amina Bello: 45000 naira" > data/RCT-000001.txt
printf 'name,salary\nEfua Nwosu,480000\n' > data/salaries.csv
echo "Ready in the folder cloud. Your bucket will be fees-receipts-$code-$account."
