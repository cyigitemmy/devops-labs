"""Counts the waste of the account in its own way, and compares. It changes nothing."""
import json
import os
import subprocess
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path

user = sys.argv[1]
here = Path(__file__).parent
regions = ["eu-north-1", "eu-west-1"]
prices = json.loads((here / "start/prices.json").read_text())
later = f"{datetime.now(UTC) + timedelta(days=60):%Y-%m-%d}"
score = 0


def run(*words, **environment):
    return subprocess.run(words, capture_output=True, text=True, env={**os.environ, **environment})


def cloud(region, *words):
    done = run("aws", "ec2", *words, "--region", region, "--output", "json")
    if done.returncode:
        sys.exit("The cloud did not answer: " + done.stderr.strip())
    return json.loads(done.stdout)


def tags(thing):
    return {t["Key"]: t["Value"] for t in thing.get("Tags", [])}


def tool(*options, **environment):
    """The report of the learner's tool: its exit code and what it found."""
    done = run(sys.executable, "waste.py", *regions, "--json", *options, **environment)
    try:
        return done.returncode, json.loads(done.stdout)
    except ValueError:
        return done.returncode, None


truth, owners = {}, set()       # id: (kind, price)
for region in regions:
    disks = {v["VolumeId"]: v for v in cloud(region, "describe-volumes")["Volumes"]}
    owners |= {tags(v).get("Owner") for v in disks.values()}
    cost = {i: v["Size"] * prices[v["VolumeType"]] for i, v in disks.items()}
    names = json.dumps(cloud(region, "describe-images", "--owners", "self"))
    wanted = [("disk", i, v, cost[i]) for i, v in disks.items() if not v.get("Attachments")]
    wanted += [("address", a["PublicIp"], a, prices["address"])
               for a in cloud(region, "describe-addresses")["Addresses"] if not a.get("InstanceId")]
    wanted += [("server", s["InstanceId"], s, sum(cost[d["Ebs"]["VolumeId"]] for d in s["BlockDeviceMappings"]))
               for r in cloud(region, "describe-instances")["Reservations"] for s in r["Instances"]
               if s["State"]["Code"] == 80]
    wanted += [("snapshot", s["SnapshotId"], s, s["VolumeSize"] * prices["snapshot"])
               for s in cloud(region, "describe-snapshots", "--owner-ids", "self")["Snapshots"]
               if s["VolumeId"] not in disks and s["SnapshotId"] not in names]
    truth |= {i: (kind, price) for kind, i, thing, price in wanted if tags(thing).get("Keep") != "yes"}

if user not in owners:
    sys.exit(f"The training cloud has no company of {user}. Run start.sh again.\nScore 0/10")
if not Path("waste.py").is_file():
    sys.exit("There is no waste.py here.\nScore 0/10")
code, report = tool("--now", later)
if not report:
    sys.exit("Your tool finds nothing yet.\nScore 0/10")


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


found = {t["id"]: t for t in report}
for kind, plural in (("disk", "disks"), ("address", "addresses"), ("server", "servers"), ("snapshot", "snapshots")):
    ids = {i for i, (k, _) in truth.items() if k == kind}
    n = len(ids & set(found))
    check(1, f"idle {plural}: {n} of {len(ids)} found", n == len(ids))
extra = sorted(set(found) - set(truth))
check(2, "nothing else is in the report" + (f", but {extra[0]} is" if extra else ""), not extra)
_, today = tool()
check(1, "things that are younger than 14 days are left alone",
      today is not None and all(t["kind"] == "address" for t in today)
      and {t["id"] for t in today} == {i for i, (k, _) in truth.items() if k == "address"})
right = all(abs(t["usd_per_month"] - truth[i][1]) < 0.02 for i, t in found.items() if i in truth)
check(1, "the prices are right, and no error looks like a good report",
      right and tool(AWS_SECRET_ACCESS_KEY="wrong", AWS_ACCESS_KEY_ID="wrong")[0] not in (0, 1))
tests = run(sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider")
last = (tests.stdout.strip().splitlines() or ["none"])[-1].strip("= ").split(" in ")[0]
check(1, f"your tests pass, with one of your own: {last}",
      tests.returncode == 0 and int(last.split()[0]) > 6)
role = [str(here / "../lab10-1/as.sh"), "waste-reader"]
reads = run(*role, sys.executable, "waste.py", *regions, "--json", "--now", later)
writes = run(*role, "aws", "ec2", "allocate-address", "--dry-run", "--region", regions[0])
check(1, "the role waste-reader is enough, and it can change nothing",
      reads.returncode == 0 and len(json.loads(reads.stdout or "[]")) == len(report)
      and "not authorized" in writes.stderr)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
