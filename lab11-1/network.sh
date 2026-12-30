#!/usr/bin/env bash
# Laboratory 10.2, Parts 2 and 3: the network, without any server.
# start.sh calls it inside the folder service.
# shellcheck disable=SC2034,SC2086,SC1091
set -euo pipefail
. ./ids.env
keep() { echo "$1=${!1}" >> ids.env; echo "$1=${!1}"; }

# Part 2: the network
VPC=$(aws ec2 create-vpc --cidr-block $NET.0.0/16 --query Vpc.VpcId \
  --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=fees},$TAGS]" \
  --output text); keep VPC
read -r ZONE_A ZONE_B < <(aws ec2 describe-availability-zones --output text \
  --filters Name=zone-type,Values=availability-zone \
  --query 'AvailabilityZones[0:2].ZoneName')

subnet() {  # subnet <name> <third number> <zone>
  aws ec2 create-subnet --vpc-id $VPC --cidr-block "$NET.$2.0/24" \
    --availability-zone "$3" --query Subnet.SubnetId --output text \
    --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=$1},$TAGS]"
}
PUBLIC_A=$(subnet public-a 1 $ZONE_A);    keep PUBLIC_A
PUBLIC_B=$(subnet public-b 2 $ZONE_B);    keep PUBLIC_B
PRIVATE_A=$(subnet private-a 11 $ZONE_A); keep PRIVATE_A
PRIVATE_B=$(subnet private-b 12 $ZONE_B); keep PRIVATE_B

# Part 3: the way to the internet
IGW=$(aws ec2 create-internet-gateway --output text \
  --query InternetGateway.InternetGatewayId \
  --tag-specifications "ResourceType=internet-gateway,Tags=[$TAGS]"); keep IGW
aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $VPC
ROUTES=$(aws ec2 create-route-table --vpc-id $VPC --output text \
  --query RouteTable.RouteTableId \
  --tag-specifications "ResourceType=route-table,Tags=[$TAGS]"); keep ROUTES
aws ec2 create-route --route-table-id $ROUTES \
  --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
aws ec2 associate-route-table --route-table-id $ROUTES --subnet-id $PUBLIC_A
aws ec2 associate-route-table --route-table-id $ROUTES --subnet-id $PUBLIC_B
