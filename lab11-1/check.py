"""Reads the service of one owner from the cloud and judges it. It changes nothing."""
import json
import os
import subprocess
import sys
import urllib.request
from datetime import datetime, timedelta

user, net, code = sys.argv[1:4]
score = 0


def aws(service, *words):
    """One question to the cloud. An empty answer if the thing does not exist."""
    done = subprocess.run(["aws", service, *words, "--output", "json"],
                          capture_output=True, text=True,
                          env={**os.environ, "AWS_PAGER": ""})
    if done.returncode:
        if "NotFound" in done.stderr or "not found" in done.stderr:
            return {}
        sys.exit("The cloud did not answer: " + done.stderr.strip())
    return json.loads(done.stdout or "{}")


def first(items):
    return items[0] if items else {}


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


owned = ["--filters", "Name=tag:Project,Values=fees-desk", f"Name=tag:Owner,Values={user}"]
vpc = next((v["VpcId"] for v in aws("ec2", "describe-vpcs", *owned)["Vpcs"]
            if v["CidrBlock"] == f"{net}.0.0/16"), "none")
subnets = {}
for s in aws("ec2", "describe-subnets", *owned)["Subnets"]:
    if s["VpcId"] == vpc:
        name = next((t["Value"] for t in s["Tags"] if t["Key"] == "Name"), "")
        subnets[name] = s["SubnetId"]
public = {subnets.get("public-a", "a"), subnets.get("public-b", "b")}
private = {subnets.get("private-a", "a"), subnets.get("private-b", "b")}
groups = {g["GroupName"]: g for g in aws("ec2", "describe-security-groups")["SecurityGroups"]
          if g["VpcId"] == vpc}
door = groups.get("fees-balancer", {}).get("GroupId", "none")
web = groups.get("fees-web", {}).get("GroupId", "none")

balancer = first([b for b in aws("elbv2", "describe-load-balancers", "--names", "fees")
                  .get("LoadBalancers", []) if b["VpcId"] == vpc])
targets = first([t for t in aws("elbv2", "describe-target-groups", "--names", "fees")
                 .get("TargetGroups", []) if t["VpcId"] == vpc])
listeners = aws("elbv2", "describe-listeners", "--load-balancer-arn",
                balancer["LoadBalancerArn"]).get("Listeners", []) if balancer else []
fleet = first([g for g in aws("autoscaling", "describe-auto-scaling-groups",
                              "--auto-scaling-group-names", "fees")["AutoScalingGroups"]
               if set(g["VPCZoneIdentifier"].split(",")) & (private | public)])
plan = {}
if fleet:
    use = fleet.get("LaunchTemplate", {})
    plan = first(aws("ec2", "describe-launch-template-versions", "--launch-template-id",
                     use.get("LaunchTemplateId", "none"), "--versions",
                     use.get("Version", "$Default")).get("LaunchTemplateVersions", [])
                 ).get("LaunchTemplateData", {})


def rules(name):
    return [(r.get("FromPort"), r.get("ToPort"), [i["CidrIp"] for i in r.get("IpRanges", [])],
             [p["GroupId"] for p in r.get("UserIdGroupPairs", [])])
            for r in groups.get(name, {}).get("IpPermissions", [])]


def good_balancer():
    return (balancer and balancer.get("Scheme") == "internet-facing"
            and {z["SubnetId"] for z in balancer["AvailabilityZones"]} == public
            and balancer.get("SecurityGroups") == [door]
            and any(a.get("TargetGroupArn") == targets.get("TargetGroupArn")
                    for item in listeners if item["Port"] == 80 for a in item["DefaultActions"]))


def good_plan():
    disks = plan.get("BlockDeviceMappings", [])
    return (plan.get("MetadataOptions", {}).get("HttpTokens") == "required"
            and bool(disks) and all(d.get("Ebs", {}).get("Encrypted") for d in disks)
            and plan.get("SecurityGroupIds") == [web] and "KeyName" not in plan)


def good_fleet():
    return (fleet and fleet["MinSize"] == 2 and fleet["MaxSize"] == 4
            and set(fleet["VPCZoneIdentifier"].split(",")) == private
            and fleet.get("TargetGroupARNs") == [targets.get("TargetGroupArn")]
            and fleet["HealthCheckType"] == "ELB")


def scales():
    found = aws("autoscaling", "describe-policies", "--auto-scaling-group-name",
                "fees")["ScalingPolicies"] if fleet else []
    return any(p["PolicyType"] == "TargetTrackingScaling"
               and p["TargetTrackingConfiguration"].get("PredefinedMetricSpecification", {})
               .get("PredefinedMetricType") == "ASGAverageCPUUtilization"
               and p["TargetTrackingConfiguration"]["TargetValue"] == 50 for p in found)


def alarm():
    a = first(aws("cloudwatch", "describe-alarms", "--alarm-names",
                  "fees-too-few-servers").get("MetricAlarms", []))
    if not a or a["MetricName"] != "HealthyHostCount" or a["Threshold"] != 2:
        return False
    where = {d["Name"]: d["Value"] for d in a["Dimensions"]}
    if not targets.get("TargetGroupArn", "-").endswith(where.get("TargetGroup", "none")):
        return False
    return any(s["TopicArn"] in a["AlarmActions"] and s["Protocol"] == "email"
               for s in aws("sns", "list-subscriptions")["Subscriptions"])


def healed():
    """One server of the group was ended, and two or more are in service again."""
    if not fleet:
        return False
    # A minute of patience: the clocks of two services are never quite the same.
    begin = datetime.fromisoformat(fleet["CreatedTime"]) - timedelta(minutes=1)
    alive = [i for i in fleet["Instances"] if i["LifecycleState"] == "InService"]
    gone = [i for r in aws("ec2", "describe-instances", "--filters",
                           "Name=tag:aws:autoscaling:groupName,Values=fees",
                           "Name=instance-state-name,Values=shutting-down,terminated")
            ["Reservations"] for i in r["Instances"]
            if datetime.fromisoformat(i["LaunchTime"]) >= begin]
    # AWS shows ended servers for about an hour only, but it keeps a diary.
    diary = [a for a in aws("autoscaling", "describe-scaling-activities",
                            "--auto-scaling-group-name", "fees")["Activities"]
             if a["Description"].startswith("Terminating") and "health" in a["Cause"]]
    return len(alive) >= 2 and bool(gone or diary)


def survives():
    """The local pair: one web server is stopped, and every question gets an answer."""
    done = subprocess.run(["docker", "ps", "-a", "--filter", "name=^two-web-", "--format",
                           "{{.State}}"], capture_output=True, text=True)
    if sorted(done.stdout.split()) != ["exited", "running"]:
        return False
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        answers = {opener.open("http://127.0.0.1:8092/", timeout=5).read().decode()
                   for _ in range(10)}
    except OSError:
        return False
    return len(answers) == 1 and answers.pop().startswith(code)


check(1, "everybody reaches the balancer, and only the balancer the servers",
      rules("fees-balancer") == [(80, 80, ["0.0.0.0/0"], [])]
      and rules("fees-web") == [(80, 80, [], [door])])
check(1, "the balancer stands in two public subnets and sends to the servers", good_balancer())
check(1, "it asks each server for /health", targets.get("HealthCheckPath") == "/health")
check(1, "the plan: IMDSv2, an encrypted disk, and no SSH key", good_plan())
check(2, "2 to 4 servers in two private subnets, judged by the balancer", good_fleet())
check(1, "the group grows when the processors are half busy", scales())
check(1, "an e-mail comes when fewer than two servers are healthy", alarm())
check(1, "tried: one server was ended, and the group replaced it", healed())
check(1, "tried on this machine: one of two is stopped, all answers come", survives())
if balancer and "amazonaws.com" in balancer["DNSName"] and not os.environ.get("QUIET"):
    print(f"Balancer: http://{balancer['DNSName']}/")
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
