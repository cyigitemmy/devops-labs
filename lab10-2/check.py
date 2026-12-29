"""Reads the network of one owner from the cloud and judges it. It changes nothing."""
import ipaddress
import json
import os
import subprocess
import sys

user, net, mode = sys.argv[1], sys.argv[2], sys.argv[3]
score = 0


def ec2(*words, owned=True):
    """One question to EC2, limited to things with the tags of this owner."""
    more = ["--filters", "Name=tag:Project,Values=fees-desk",
            f"Name=tag:Owner,Values={user}"] if owned else []
    done = subprocess.run(["aws", "ec2", *words, *more, "--output", "json"],
                          capture_output=True, text=True,
                          env={**os.environ, "AWS_PAGER": ""})
    if done.returncode:
        sys.exit("The cloud did not answer: " + done.stderr.strip())
    return json.loads(done.stdout)


def tag(thing, key):
    return next((t["Value"] for t in thing.get("Tags", []) if t["Key"] == key), "")


servers = [i for r in ec2("describe-instances")["Reservations"] for i in r["Instances"]
           if i["State"]["Name"] != "terminated"]
volumes = ec2("describe-volumes")["Volumes"]
vpcs = ec2("describe-vpcs")["Vpcs"]

if mode == "clean":
    left = [i["InstanceId"] for i in servers] + [v["VolumeId"] for v in volumes]
    left += [v["VpcId"] for v in vpcs]
    left += [a["AllocationId"] for a in ec2("describe-addresses")["Addresses"]]
    left += [g["GroupId"] for g in ec2("describe-security-groups")["SecurityGroups"]]
    left += [k["KeyName"] for k in ec2("describe-key-pairs")["KeyPairs"]]
    if left:
        sys.exit("STILL THERE: " + " ".join(sorted(set(left))))
    print(f"Nothing of {user} is left in this region.")
    sys.exit(0)


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


vpc = next((v for v in vpcs if v["CidrBlock"] == f"{net}.0.0/16"), {"VpcId": "none"})
inside = {"VpcId": vpc["VpcId"]}
subnets = {tag(s, "Name"): s for s in ec2("describe-subnets")["Subnets"]
           if s["VpcId"] == vpc["VpcId"]}
names = ["public-a", "public-b", "private-a", "private-b"]
have_all = all(n in subnets for n in names)
tables = [t for t in ec2("describe-route-tables", owned=False)["RouteTables"]
          if t["VpcId"] == vpc["VpcId"]]
groups = {g["GroupName"]: g for g in ec2("describe-security-groups", owned=False)["SecurityGroups"]
          if g["VpcId"] == vpc["VpcId"]}
machine = {tag(i, "Name"): i for i in servers
           if i["VpcId"] == vpc["VpcId"] and i["State"]["Name"] == "running"}
web, db = machine.get("web", {}), machine.get("db", {})


def good_subnets():
    if not have_all:
        return False
    zones = {n: subnets[n]["AvailabilityZone"] for n in names}
    ranges = [ipaddress.ip_network(subnets[n]["CidrBlock"]) for n in names]
    return (zones["public-a"] == zones["private-a"] != zones["public-b"] == zones["private-b"]
            and all(r.prefixlen == 24 for r in ranges))


def to_internet(name):
    """Does the route table of this subnet lead to an internet gateway?"""
    own = [t for t in tables if any(a.get("SubnetId") == subnets[name]["SubnetId"]
                                    for a in t["Associations"])]
    main = [t for t in tables if any(a.get("Main") for a in t["Associations"])]
    return any(r.get("DestinationCidrBlock") == "0.0.0.0/0"
               and (r.get("GatewayId", "").startswith("igw-") or r.get("NatGatewayId"))
               for t in (own or main) for r in t["Routes"])


def doors(name):
    """All open ports of a group: {port: [who]}"""
    result = {}
    for rule in groups.get(name, {}).get("IpPermissions", []):
        port = (rule.get("FromPort", "all"), rule.get("ToPort", "all"))
        who = [r["CidrIp"] for r in rule.get("IpRanges", [])]
        who += [r["CidrIpv6"] for r in rule.get("Ipv6Ranges", [])]
        who += [r["GroupId"] for r in rule.get("UserIdGroupPairs", [])]
        result[port] = result.get(port, []) + who
    return result


def web_doors():
    d = doors("fees-web")
    return (set(d) == {(80, 80), (22, 22)} and d[(80, 80)] == ["0.0.0.0/0"]
            and len(d[(22, 22)]) == 1 and d[(22, 22)][0].endswith("/32"))


def db_doors():
    return ("fees-web" in groups
            and doors("fees-db") == {(5432, 5432): [groups["fees-web"]["GroupId"]]})


def in_group(server, name):
    card = server.get("NetworkInterfaces", [])
    return [g["GroupId"] for n in card for g in n["Groups"]] == [
        groups.get(name, {}).get("GroupId", "-")]


def hardened(server):
    disks = [m["Ebs"]["VolumeId"] for m in server.get("BlockDeviceMappings", [])]
    return (server.get("MetadataOptions", {}).get("HttpTokens") == "required" and bool(disks)
            and all(v["Encrypted"] for v in volumes if v["VolumeId"] in disks)
            and {v["VolumeId"] for v in volumes} >= set(disks))


check(1, f"your VPC has the range {net}.0.0/16", vpc["VpcId"] != "none")
check(2, "four subnets of /24 lie in two zones, public and private in each", good_subnets())
check(2, "only the two public subnets lead to the internet", have_all
      and [to_internet(n) for n in names] == [True, True, False, False])
check(1, "web: port 80 for everybody, port 22 for one address only", web_doors())
check(1, "database: port 5432, and only for the web group", db_doors())
check(1, "the web server is public, the database server is not", have_all
      and web.get("SubnetId") == subnets["public-a"]["SubnetId"] and web.get("PublicIpAddress")
      and db.get("SubnetId") == subnets["private-a"]["SubnetId"] and not db.get("PublicIpAddress")
      and in_group(web, "fees-web") and in_group(db, "fees-db"))
check(2, "both servers demand IMDSv2, and their disks are encrypted",
      bool(web) and bool(db) and hardened(web) and hardened(db))
if web.get("PublicIpAddress") and "127.0.0.1" not in os.environ.get("ENDPOINT", ""):
    print(f"Now open http://{web['PublicIpAddress']}/ in your browser.")
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
