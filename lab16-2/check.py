"""Tries the learner's tool in a cloud of its own (Moto, in memory), and then reads
the real or the training account. It changes nothing in that account."""
import contextlib
import io
import os
import random
import subprocess
import sys
from datetime import UTC, datetime, timedelta

import boto3
from moto import mock_aws

user, mode = sys.argv[1], sys.argv[2]
ec2 = boto3.client("ec2")
score = 0


def tags(thing):
    return {t["Key"]: t["Value"] for t in thing.get("Tags", [])}


def mine():
    return [{"Name": "tag:Lab", "Values": ["16.2"]}, {"Name": "tag:Owner", "Values": [user]}]


def pages(operation, key, **options):
    return [thing for page in ec2.get_paginator(operation).paginate(**options) for thing in page[key]]


try:
    disks = {v["VolumeId"]: v for v in pages("describe_volumes", "Volumes", Filters=mine())}
    snapshots = pages("describe_snapshots", "Snapshots", OwnerIds=["self"], Filters=mine())
    servers = {tags(s)["Name"]: s for r in pages("describe_instances", "Reservations", Filters=mine())
               for s in r["Instances"] if s["State"]["Name"] != "terminated"}
except Exception as error:
    sys.exit(f"The cloud did not answer: {error}\nScore 0/10")
if mode == "clean":
    left = [*disks, *(s["SnapshotId"] for s in snapshots), *(s["InstanceId"] for s in servers.values())]
    if left:
        sys.exit("STILL THERE: " + " ".join(left))
    print(f"Nothing of {user} is left.")
    sys.exit(0)
if "fees-db" not in servers or not disks:
    sys.exit(f"There are no servers of {user}. Run start.sh first.\nScore 0/10")
if not any(tags(s).get("MadeBy") == "backup.py" and "Night" not in tags(s) for s in snapshots):
    sys.exit("You have made no snapshot yet.\nScore 0/10")


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


# 1. The tool itself, in a cloud that exists only here
sys.path.insert(0, ".")
quiet = contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO())


def right_choice(tool):
    dice = random.Random(user)
    for keep in (1, 2, 3, 5):
        made = [{"SnapshotId": f"s{n}", "VolumeId": dice.choice("abc"), "State": dice.choice(["completed"] * 5 + ["error", "pending"]),
                 "StartTime": datetime(2027, 1, 1, tzinfo=UTC) + timedelta(minutes=dice.randrange(10**6))} for n in range(40)]
        wanted = set()
        for disk in "abc":
            good = sorted((s for s in made if s["VolumeId"] == disk and s["State"] == "completed"), key=lambda s: s["StartTime"])
            wanted |= {s["SnapshotId"] for s in good[:-keep]}
        if {s["SnapshotId"] for s in tool.to_delete(list(made), keep)} != wanted:
            return False
    return True


def careful(tool):
    saved = dict(os.environ)
    for name in ("AWS_PROFILE", "AWS_ENDPOINT_URL", "AWS_SESSION_TOKEN"):
        os.environ.pop(name, None)
    os.environ |= {"AWS_ACCESS_KEY_ID": "test", "AWS_SECRET_ACCESS_KEY": "test",
                   "AWS_DEFAULT_REGION": "eu-north-1", "AWS_CONFIG_FILE": "/dev/null"}
    try:
        with mock_aws():
            boto3.DEFAULT_SESSION = None
            cloud = boto3.client("ec2")
            disk = cloud.create_volume(AvailabilityZone="eu-north-1a", Size=1, VolumeType="gp3", TagSpecifications=[
                {"ResourceType": "volume", "Tags": [{"Key": "Backup", "Value": "daily"}]}])["VolumeId"]
            hand = {cloud.create_snapshot(VolumeId=disk)["SnapshotId"] for _ in range(2)}

            def count():
                return {s["SnapshotId"] for s in cloud.describe_snapshots(OwnerIds=["self"])["Snapshots"]}
            for _ in range(4):
                tool.main(["create"])
            before = count()
            tool.main(["clean", "--keep", "1"])
            same = count() == before
            tool.main(["clean", "--keep", "1", "--yes"])
            after = count()
            return same and len(before) - len(after) == 3 and hand <= after
    finally:
        os.environ.clear()
        os.environ.update(saved)


def attempt(question):
    try:
        with quiet[0], quiet[1]:
            import backup
            return question(backup)
    except (Exception, SystemExit):
        return False


check(2, "of each disk, the newest complete snapshots stay", attempt(right_choice))
check(1, "'clean' waits for --yes, and touches only its own snapshots", attempt(careful))
done = subprocess.run([sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider"], capture_output=True, text=True)
last = (done.stdout.strip().splitlines() or ["0 tests"])[-1].strip("= ").split(" in ")[0]
check(1, f"your tests pass, with one of your own: {last}", done.returncode == 0 and int(last.split()[0]) > 5)

# 2. What is in the account now
own = [s for s in snapshots if tags(s).get("MadeBy") == "backup.py" and s["State"] == "completed"]
fresh = {s["VolumeId"] for s in own if "Night" not in tags(s)}
daily = [v for v, disk in disks.items() if tags(disk).get("Backup") == "daily"]
check(1, "every disk with the tag Backup=daily has a new snapshot", bool(daily) and set(daily) <= fresh)
counts = [sum(s["VolumeId"] == v for s in own) for v in {s["VolumeId"] for s in own}]
check(1, f"no disk has more than 3 of them: {sorted(counts)}",
      max(counts) <= 3 and len(own) >= 6 and not any(tags(s).get("Night") in ("1", "2") for s in own))
check(1, "the snapshot that was made by hand is still there", any("Reason" in tags(s) for s in snapshots))
place = {d["DeviceName"]: d["Ebs"]["VolumeId"] for d in servers["fees-db"]["BlockDeviceMappings"]}.get("/dev/sdf")
new = disks.get(place, {})
source = next((s for s in snapshots if s["SnapshotId"] == new.get("SnapshotId")), {})
check(2, "fees-db runs with a restored disk",
      servers["fees-db"]["State"]["Name"] == "running" and tags(source).get("Name") == "fees-db"
      and new["AvailabilityZone"] == servers["fees-db"]["Placement"]["AvailabilityZone"]
      and new["VolumeType"] == "gp3" and tags(new).get("Backup") == "daily")
old = disks.get(source.get("VolumeId"), {})
check(1, "the damaged disk is kept, and it says what replaced it",
      bool(place) and tags(old).get("ReplacedBy") == place and tags(old).get("Backup") == "no")
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
