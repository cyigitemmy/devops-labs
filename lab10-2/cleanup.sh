#!/usr/bin/env bash
# Removes what Laboratory 10.2 created: only things with the tags Project=fees-desk
# and Owner=<username>, in the region that you use now. It asks first.
# Usage: ./cleanup.sh <username>
set -euo pipefail
user=${1:?Usage: ./cleanup.sh <username>}
export AWS_PAGER=""
mine=("Name=tag:Project,Values=fees-desk" "Name=tag:Owner,Values=$user")
list() { aws ec2 "$1" --filters "${mine[@]}" "${@:3}" --query "$2" --output text; }

servers=$(list describe-instances 'Reservations[].Instances[].InstanceId' \
  Name=instance-state-name,Values=pending,running,stopping,stopped)
vpcs=$(list describe-vpcs 'Vpcs[].VpcId')
echo "This deletes, for ever, in the region $(aws configure get region):"
echo "  servers and their disks: ${servers:-none}"
echo "  networks:                ${vpcs:-none}"
read -r -p "Type yes to go on: " answer
[ "$answer" = yes ] || { echo "Nothing was deleted."; exit 1; }

# From the inside to the outside: a network with something in it cannot be deleted.
if [ -n "$servers" ]; then
  # shellcheck disable=SC2086  # several IDs, separated by spaces
  aws ec2 terminate-instances --instance-ids $servers >/dev/null
  echo "Waiting until the servers are gone (one or two minutes) ..."
  # shellcheck disable=SC2086
  aws ec2 wait instance-terminated --instance-ids $servers
fi
for vpc in $vpcs; do  # the endpoint of the challenge
  for point in $(aws ec2 describe-vpc-endpoints --filters "Name=vpc-id,Values=$vpc" \
      --query 'VpcEndpoints[?State!=`deleted`].VpcEndpointId' --output text); do
    # The training cloud cannot delete an endpoint that was made without a type.
    if aws ec2 delete-vpc-endpoints --vpc-endpoint-ids "$point" >/dev/null 2>&1; then
      echo "deleted $point"; else echo "could not delete $point; going on"; fi; done
done
# Rules that name another group must go before the groups.
for group in $(list describe-security-groups 'SecurityGroups[].GroupId'); do
  for rule in $(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$group" \
      --query 'SecurityGroupRules[?!IsEgress].SecurityGroupRuleId' --output text); do
    aws ec2 revoke-security-group-ingress --group-id "$group" \
      --security-group-rule-ids "$rule" >/dev/null; done
done
for group in $(list describe-security-groups 'SecurityGroups[].GroupId'); do
  aws ec2 delete-security-group --group-id "$group" >/dev/null; echo "deleted $group"; done
for link in $(list describe-route-tables 'RouteTables[].Associations[?!Main][].RouteTableAssociationId'); do
  aws ec2 disassociate-route-table --association-id "$link"; done
for subnet in $(list describe-subnets 'Subnets[].SubnetId'); do
  aws ec2 delete-subnet --subnet-id "$subnet"; echo "deleted $subnet"; done
for table in $(list describe-route-tables 'RouteTables[].RouteTableId'); do
  aws ec2 delete-route-table --route-table-id "$table"; echo "deleted $table"; done
list describe-internet-gateways 'InternetGateways[].[InternetGatewayId,Attachments[0].VpcId]' |
  while read -r gateway vpc; do
    [ "$vpc" = None ] || aws ec2 detach-internet-gateway --internet-gateway-id "$gateway" --vpc-id "$vpc"
    aws ec2 delete-internet-gateway --internet-gateway-id "$gateway"; echo "deleted $gateway"; done
for vpc in $vpcs; do aws ec2 delete-vpc --vpc-id "$vpc"; echo "deleted $vpc"; done
for key in $(list describe-key-pairs 'KeyPairs[].KeyName'); do
  aws ec2 delete-key-pair --key-name "$key" >/dev/null; echo "deleted key $key"; done
"$(dirname "$0")/check.sh" "$user" clean
