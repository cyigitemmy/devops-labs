"""Makes two small servers with a data disk each, and the snapshots of four nights.

Usage: account.py <username>
"""
import sys
import time

import boto3

user = sys.argv[1]
ec2 = boto3.client("ec2")


def tags(kind, name, **more):
    pairs = {"Name": name, "Owner": user, "Project": "fees-desk", "Lab": "16.2", **more}
    return [{"ResourceType": kind, "Tags": [{"Key": k, "Value": v} for k, v in pairs.items()]}]


mine = [{"Name": "tag:Lab", "Values": ["16.2"]}, {"Name": "tag:Owner", "Values": [user]}]
if ec2.describe_volumes(Filters=mine)["Volumes"]:
    sys.exit("The servers of this laboratory are there already.")
images = ec2.describe_images(Owners=["099720109477"], Filters=[
    {"Name": "name", "Values": ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]}])["Images"]
image = max(images, key=lambda i: i["CreationDate"])["ImageId"]
servers = {}
for name in ("fees-db", "fees-web"):
    servers[name] = ec2.run_instances(
        ImageId=image, InstanceType="t3.micro", MinCount=1, MaxCount=1,
        TagSpecifications=tags("instance", name))["Instances"][0]
ec2.get_waiter("instance_running").wait(InstanceIds=[s["InstanceId"] for s in servers.values()])
disks = {}
for name, server in servers.items():
    disks[name] = ec2.create_volume(
        AvailabilityZone=server["Placement"]["AvailabilityZone"], Size=2, VolumeType="gp3",
        TagSpecifications=tags("volume", name, Backup="daily"))["VolumeId"]
    ec2.get_waiter("volume_available").wait(VolumeIds=[disks[name]])
    ec2.attach_volume(VolumeId=disks[name], InstanceId=server["InstanceId"], Device="/dev/sdf")


def snapshot(name, **more):
    made = ec2.create_snapshot(VolumeId=disks[name], TagSpecifications=tags("snapshot", name, **more))
    ec2.get_waiter("snapshot_completed").wait(SnapshotIds=[made["SnapshotId"]])
    time.sleep(1.1)             # AWS gives the time in whole seconds here


snapshot("fees-db", Reason="before the move to version 18")       # made by hand
for night in "1234":
    for name in disks:
        snapshot(name, Backup="daily", MadeBy="backup.py", Night=night)
print("Two servers, two data disks and nine snapshots are there.")
