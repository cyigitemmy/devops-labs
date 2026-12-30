#!/usr/bin/env bash
# Model answer: the commands of the laboratory, in order.
# Run it inside the folder service.
# shellcheck disable=SC2034,SC2086,SC1091,SC2016
set -euo pipefail
. ./ids.env
keep() { echo "$1=${!1}" >> ids.env; echo "$1=${!1}"; }

# Part 2: the doors
group() {  # group <name> <description>
  aws ec2 create-security-group --vpc-id $VPC \
    --group-name "$1" --description "$2" \
    --tag-specifications "ResourceType=security-group,Tags=[$TAGS]" \
    --query GroupId --output text
}
DOOR=$(group fees-balancer "Load balancer"); keep DOOR
WEB=$(group fees-web "Web servers");         keep WEB
aws ec2 authorize-security-group-ingress --group-id $DOOR \
  --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $WEB \
  --protocol tcp --port 80 --source-group $DOOR

# Part 3: the balancer
TARGETS=$(aws elbv2 create-target-group --name fees --vpc-id $VPC \
  --protocol HTTP --port 80 --health-check-path /health \
  --health-check-interval-seconds 10 --healthy-threshold-count 2 \
  --unhealthy-threshold-count 2 --tags $LABELS \
  --query 'TargetGroups[0].TargetGroupArn' --output text); keep TARGETS
BALANCER=$(aws elbv2 create-load-balancer --name fees --type application \
  --scheme internet-facing \
  --subnets $PUBLIC_A $PUBLIC_B --security-groups $DOOR --tags $LABELS \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text); keep BALANCER
aws elbv2 create-listener --load-balancer-arn $BALANCER \
  --protocol HTTP --port 80 \
  --default-actions Type=forward,TargetGroupArn=$TARGETS
ADDRESS=$(aws elbv2 describe-load-balancers --names fees \
  --query 'LoadBalancers[0].DNSName' --output text); keep ADDRESS

# Part 4: the plan of a server
NAME="ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"
IMAGE=$(aws ec2 describe-images --owners 099720109477 --output text \
  --filters "Name=name,Values=$NAME" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId'); keep IMAGE
cat > template.json <<END
{
  "ImageId": "$IMAGE",
  "InstanceType": "t3.micro",
  "SecurityGroupIds": ["$WEB"],
  "UserData": "$(base64 -w0 web.sh)",
  "MetadataOptions": { "HttpTokens": "required" },
  "BlockDeviceMappings": [{
    "DeviceName": "/dev/sda1",
    "Ebs": { "VolumeSize": 8, "VolumeType": "gp3",
             "Encrypted": true, "DeleteOnTermination": true }
  }]
}
END
aws ec2 create-launch-template --launch-template-name fees \
  --launch-template-data file://template.json \
  --tag-specifications "ResourceType=launch-template,Tags=[$TAGS]"

# Part 5: the group
aws autoscaling create-auto-scaling-group --auto-scaling-group-name fees \
  --launch-template 'LaunchTemplateName=fees,Version=$Latest' \
  --min-size 2 --desired-capacity 2 --max-size 4 \
  --vpc-zone-identifier "$PRIVATE_A,$PRIVATE_B" \
  --target-group-arns $TARGETS \
  --health-check-type ELB --health-check-grace-period 180 \
  --tags Key=Name,Value=web $LABELS
aws autoscaling put-scaling-policy --auto-scaling-group-name fees \
  --policy-name cpu-50 --policy-type TargetTrackingScaling \
  --target-tracking-configuration file://cpu.json

# Part 6: the alarm
TOPIC=$(aws sns create-topic --name fees-alarm --tags $LABELS \
  --query TopicArn --output text); keep TOPIC
aws sns subscribe --topic-arn $TOPIC --protocol email \
  --notification-endpoint $EMAIL
aws cloudwatch put-metric-alarm --alarm-name fees-too-few-servers \
  --namespace AWS/ApplicationELB --metric-name HealthyHostCount \
  --dimensions Name=TargetGroup,Value=${TARGETS##*:} \
    Name=LoadBalancer,Value=${BALANCER#*loadbalancer/} \
  --statistic Minimum --period 60 --evaluation-periods 1 \
  --comparison-operator LessThanThreshold --threshold 2 \
  --alarm-actions $TOPIC --tags $LABELS

# Part 7: take one away
list() { aws elbv2 describe-target-health --target-group-arn $TARGETS \
  --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State]' \
  --output text; }
list
ONE=$(list | head -n 1 | cut -f1)
aws ec2 terminate-instances --instance-ids $ONE \
  --query 'TerminatingInstances[].[InstanceId,CurrentState.Name]' --output text
