"""Fills two regions of the training cloud with the things of a small company.

Usage: account.py <username>      It never works in a real account.
"""
import random
import sys

import boto3

user = sys.argv[1]
session = boto3.Session()
if "127.0.0.1" not in boto3.client("ec2").meta.endpoint_url:
    sys.exit("This is not the training cloud. I do nothing in a real account.")
dice = random.Random(f"lab16-{user}")


def tags(kind, name, **more):
    pairs = {"Name": name, "Owner": user, "Lab": "16.1", **more}
    return [{"ResourceType": kind, "Tags": [{"Key": k, "Value": v} for k, v in pairs.items()]}]


def keep(chance=0.25):
    return {"Keep": "yes"} if dice.random() < chance else {}


for region, servers in (("eu-north-1", 7), ("eu-west-1", 4)):
    ec2 = boto3.client("ec2", region_name=region)
    if ec2.describe_volumes(Filters=[{"Name": "tag:Lab", "Values": ["16.1"]}])["Volumes"]:
        sys.exit("The company is there already. Restart the training cloud for a new one.")
    zone = ec2.describe_availability_zones()["AvailabilityZones"][0]["ZoneName"]
    image = ec2.describe_images(Owners=["099720109477"])["Images"][0]["ImageId"]
    for spare in ec2.describe_snapshots(OwnerIds=["self"])["Snapshots"]:   # only Moto shows
        ec2.create_tags(Resources=[spare["SnapshotId"]], Tags=[            # this one: it belongs
            {"Key": "Keep", "Value": "yes"}, {"Key": "Name", "Value": "public-image"}])  # to Ubuntu
    for n in range(servers):
        kind = dice.choice(["web", "report", "test"])
        size = dice.choice([8, 16, 40])
        server = ec2.run_instances(
            ImageId=image, InstanceType="t3.micro", MinCount=1, MaxCount=1,
            BlockDeviceMappings=[{"DeviceName": "/dev/sda1", "Ebs": {"VolumeSize": size, "VolumeType": "gp3"}}],
            TagSpecifications=tags("instance", f"{kind}-{n}", **keep(0.2)))["Instances"][0]["InstanceId"]
        if n == 0:                                             # an image of our own
            ec2.create_image(InstanceId=server, Name=f"golden-{region}")
        if n in (1, 2) or dice.random() < 0.25:
            ec2.stop_instances(InstanceIds=[server])
        elif n % 2:
            address = ec2.allocate_address(Domain="vpc", TagSpecifications=tags("elastic-ip", f"{kind}-{n}"))
            ec2.associate_address(InstanceId=server, AllocationId=address["AllocationId"])
    for n in range(dice.randint(2, 3)):
        ec2.allocate_address(Domain="vpc", TagSpecifications=tags("elastic-ip", f"old-{n}", **(keep() if n else {})))
    for n in range(dice.randint(7, 11)):                       # disks without a server
        disk = ec2.create_volume(
            AvailabilityZone=zone, Size=dice.choice([5, 20, 50, 100]), VolumeType=dice.choice(["gp2", "gp3"]),
            TagSpecifications=tags("volume", f"data-{n}", **(keep() if n > 1 else {"Keep": "no"} if n else {})))["VolumeId"]
        if n % 3 == 0:                                         # a snapshot, and its disk stays or goes
            snapshot = ec2.create_snapshot(VolumeId=disk, TagSpecifications=tags("snapshot", f"copy-{n}", **(keep() if n else {})))
            ec2.get_waiter("snapshot_completed").wait(SnapshotIds=[snapshot["SnapshotId"]])
            if n % 2 == 0:
                ec2.delete_volume(VolumeId=disk)
print(f"The company of {user} is there, in eu-north-1 and eu-west-1.")
