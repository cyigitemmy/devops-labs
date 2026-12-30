#!/usr/bin/env bash
# Removes what Laboratory 11.1 created, and then its network. It asks first.
# Usage: ./cleanup.sh <username>
set -euo pipefail
user=${1:?Usage: ./cleanup.sh <username>}
here=$(cd "$(dirname "$0")" && pwd); export AWS_PAGER=""
owner() { [[ $(cat) == *"$user"* ]]; }   # is this thing mine?
echo "This deletes, for ever, in the region $(aws configure get region):"
echo "  the group, balancer, alarm and network of $user"
read -r -p "Type yes to go on: " answer
[ "$answer" = yes ] || { echo "Nothing was deleted."; exit 1; }

# First the group. As long as it lives, it replaces every server that you delete.
if aws autoscaling describe-tags --output text \
    --filters Name=auto-scaling-group,Values=fees Name=key,Values=Owner | owner; then
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name fees --force-delete
  echo "deleted group fees"
fi
balancer=$(aws elbv2 describe-load-balancers --names fees --output text \
  --query 'LoadBalancers[0].LoadBalancerArn' 2>/dev/null || true)
if [ -n "$balancer" ] && aws elbv2 describe-tags --resource-arns "$balancer" --output text | owner; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$balancer"
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$balancer"
  echo "deleted balancer fees"
fi
targets=$(aws elbv2 describe-target-groups --names fees --output text \
  --query 'TargetGroups[0].TargetGroupArn' 2>/dev/null || true)
if [ -n "$targets" ] && aws elbv2 describe-tags --resource-arns "$targets" --output text | owner; then
  aws elbv2 delete-target-group --target-group-arn "$targets"
  echo "deleted target group fees"
fi
for plan in $(aws ec2 describe-launch-templates --output text \
    --filters "Name=tag:Owner,Values=$user" --query 'LaunchTemplates[].LaunchTemplateId'); do
  aws ec2 delete-launch-template --launch-template-id "$plan" >/dev/null; echo "deleted $plan"; done
aws cloudwatch delete-alarms --alarm-names fees-too-few-servers
for topic in $(aws sns list-topics --query 'Topics[].TopicArn' --output text); do
  if [[ $topic == *:fees-alarm ]]; then
    aws sns delete-topic --topic-arn "$topic"; echo "deleted topic fees-alarm"; fi; done

# The balancer leaves network cards behind for some minutes. They block the network.
for vpc in $(aws ec2 describe-vpcs --query 'Vpcs[].VpcId' --output text \
    --filters Name=tag:Project,Values=fees-desk "Name=tag:Owner,Values=$user"); do
  for _ in {1..60}; do
    cards=$(aws ec2 describe-network-interfaces --output text \
      --filters "Name=vpc-id,Values=$vpc" "Name=description,Values=ELB app/fees/*" \
      --query 'NetworkInterfaces[].NetworkInterfaceId')
    [ -n "$cards" ] || break
    echo "waiting for the network cards of the balancer ..."; sleep 15
  done
done
echo "Now servers and network, with cleanup.sh of Laboratory 10.2:"
"$here/../lab10-2/cleanup.sh" "$user" <<<yes
