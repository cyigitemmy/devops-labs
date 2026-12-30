#!/usr/bin/env bash
# The commands of the Practice Set of Chapter 11, in order.
# shellcheck disable=SC2086
set -uo pipefail
aws cloudformation create-stack --stack-name fees-queue \
  --template-body file://queue.yaml
aws cloudformation wait stack-create-complete --stack-name fees-queue
output() { aws cloudformation describe-stacks --stack-name fees-queue \
  --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" \
  --output text; }
QUEUE=$(output Queue); TABLE=$(output Table); FAILED=$(output Failed)

aws sqs send-message --queue-url $QUEUE --message-body RCT-000001
receive() { aws sqs receive-message --queue-url $QUEUE \
  --query 'Messages[].Body' --output text; }
receive
receive
sleep 21
receive
sleep 21
receive
aws sqs get-queue-attributes --queue-url $FAILED --output text \
  --attribute-names ApproximateNumberOfMessages

pay() { aws dynamodb put-item --table-name $TABLE \
  --item '{"id": {"S": "PAY-17"}, "naira": {"N": "45000"}}' \
  --condition-expression 'attribute_not_exists(id)' &&
  echo "stored"; }
pay
pay
