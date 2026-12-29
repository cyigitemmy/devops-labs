#!/usr/bin/env bash
# Model answer: the commands of the laboratory, in order. Run it inside the
# folder network. Usage: create.sh <public key file>
# shellcheck disable=SC2034,SC2086,SC1091,SC2016
set -euo pipefail
key=${1:-$HOME/.ssh/id_ed25519.pub}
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

# Part 4: the security groups
group() {  # group <name> <description>
  aws ec2 create-security-group --vpc-id $VPC \
    --group-name "$1" --description "$2" \
    --tag-specifications "ResourceType=security-group,Tags=[$TAGS]" \
    --query GroupId --output text
}
WEB=$(group fees-web "Web server"); keep WEB
DB=$(group fees-db "Database");     keep DB
MY_IP=${MY_IP:-$(curl -fsS https://checkip.amazonaws.com)}
aws ec2 authorize-security-group-ingress --group-id $WEB \
  --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $WEB \
  --protocol tcp --port 22 --cidr "$MY_IP/32"
aws ec2 authorize-security-group-ingress --group-id $DB \
  --protocol tcp --port 5432 --source-group $WEB

# Part 5: the servers
aws ec2 import-key-pair --key-name fees --public-key-material "fileb://$key" \
  --tag-specifications "ResourceType=key-pair,Tags=[$TAGS]"
NAME="ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"
IMAGE=$(aws ec2 describe-images --owners 099720109477 --output text \
  --filters "Name=name,Values=$NAME" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId'); keep IMAGE

DISK="VolumeSize=8,VolumeType=gp3,Encrypted=true,DeleteOnTermination=true"
server() {  # server <name> <subnet> <security group> <more options...>
  aws ec2 run-instances --image-id $IMAGE --instance-type t3.micro \
    --key-name fees --subnet-id "$2" --security-group-ids "$3" \
    --user-data "file://$1.sh" --metadata-options HttpTokens=required \
    --block-device-mappings "DeviceName=/dev/sda1,Ebs={$DISK}" \
    --tag-specifications \
    "ResourceType=instance,Tags=[{Key=Name,Value=$1},$TAGS]" \
    "ResourceType=volume,Tags=[$TAGS]" \
    --query 'Instances[0].InstanceId' --output text "${@:4}"
}
WEB_SERVER=$(server web $PUBLIC_A $WEB --associate-public-ip-address)
keep WEB_SERVER
DB_SERVER=$(server db $PRIVATE_A $DB --no-associate-public-ip-address)
keep DB_SERVER
aws ec2 wait instance-running --instance-ids $WEB_SERVER $DB_SERVER
aws ec2 describe-instances --instance-ids $WEB_SERVER $DB_SERVER \
  --output table --query 'Reservations[].Instances[].
  [Tags[?Key==`Name`]|[0].Value,PrivateIpAddress,PublicIpAddress]'
