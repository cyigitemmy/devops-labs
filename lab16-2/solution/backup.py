#!/usr/bin/env python3
"""Backs up the disks with the tag Backup=daily, and brings them back.

It deletes only snapshots that it made itself.
"""
import argparse
import sys
from datetime import UTC, datetime

import boto3
from botocore.exceptions import BotoCoreError, ClientError

MINE = {"MadeBy": "backup.py"}      # on every snapshot of this tool


# Part 1: small helpers for tags
def tags_of(thing):
    """The list of pairs that AWS gives, as a dictionary."""
    return {pair["Key"]: pair["Value"] for pair in thing.get("Tags", [])
            if not pair["Key"].startswith("aws:")}      # those belong to AWS


def as_tags(kind, pairs):
    """The way back: a dictionary, as the list that AWS wants."""
    return [{"ResourceType": kind,
             "Tags": [{"Key": k, "Value": v} for k, v in pairs.items()]}]


def with_tags(pairs):
    return [{"Name": f"tag:{key}", "Values": [value]}
            for key, value in pairs.items()]


# Part 2: the decision. Nothing here speaks to the cloud.
def to_delete(snapshots, keep):
    """The snapshots that are too many: of each disk, the newest stay."""
    by_disk = {}
    for snapshot in snapshots:
        if snapshot["State"] == "completed":
            by_disk.setdefault(snapshot["VolumeId"], []).append(snapshot)
    too_many = []
    for group in by_disk.values():
        group.sort(key=lambda snapshot: snapshot["StartTime"], reverse=True)
        too_many += group[keep:]
    return too_many


# Part 3: questions to the cloud, and orders
def ask(ec2, operation, key, **options):
    for page in ec2.get_paginator(operation).paginate(**options):
        yield from page[key]


def my_snapshots(ec2):
    return list(ask(ec2, "describe_snapshots", "Snapshots",
                    OwnerIds=["self"], Filters=with_tags(MINE)))


def create(ec2, options):
    """One new snapshot of every disk with the tag Backup=daily."""
    disks = list(ask(ec2, "describe_volumes", "Volumes",
                     Filters=with_tags({"Backup": "daily"})))
    if not disks:
        print("backup: no disk has the tag Backup=daily", file=sys.stderr)
        return 1
    made = []
    for disk in disks:
        snapshot = ec2.create_snapshot(
            VolumeId=disk["VolumeId"],
            TagSpecifications=as_tags("snapshot", tags_of(disk) | MINE))
        made.append(snapshot["SnapshotId"])
        print(f"{snapshot['SnapshotId']} of {tags_of(disk).get('Name')}")
    ec2.get_waiter("snapshot_completed").wait(SnapshotIds=made)
    print(f"{len(made)} snapshot(s) complete.")
    return 0


def show(ec2, options):
    """All snapshots, and a bad exit code if a disk has no fresh one."""
    now, newest = datetime.now(UTC), {}
    for snapshot in sorted(my_snapshots(ec2), key=lambda s: s["StartTime"]):
        name = tags_of(snapshot).get("Name", "-")
        hours = (now - snapshot["StartTime"]).total_seconds() / 3600
        print(f"{snapshot['SnapshotId']} {name:<10} {snapshot['State']:<10}"
              f"{hours:>6.1f} hours old")
        if snapshot["State"] == "completed":
            newest[snapshot["VolumeId"]] = hours
    late = [disk for disk in ask(ec2, "describe_volumes", "Volumes",
                                 Filters=with_tags({"Backup": "daily"}))
            if newest.get(disk["VolumeId"], 1e9) > options.max_age]
    for disk in late:
        print(f"NO FRESH BACKUP of {tags_of(disk).get('Name')}")
    return 1 if late else 0


def clean(ec2, options):
    """Deletes the snapshots that are too many, but only after --yes."""
    doomed = to_delete(my_snapshots(ec2), options.keep)
    for snapshot in doomed:
        name = tags_of(snapshot).get("Name")
        print(f"{'delete' if options.yes else 'would delete'} "
              f"{snapshot['SnapshotId']} of {name}, {snapshot['StartTime']:%c}")
        if options.yes:
            ec2.delete_snapshot(SnapshotId=snapshot["SnapshotId"])
    print(f"{len(doomed)} snapshot(s)" + ("." if options.yes else
          ". Nothing is deleted yet. If the list is right, add --yes."))
    return 0


def restore(ec2, options):
    """A new disk from a snapshot, in the place of the damaged one."""
    snapshot = ec2.describe_snapshots(
        SnapshotIds=[options.snapshot])["Snapshots"][0]
    old = ec2.describe_volumes(VolumeIds=[snapshot["VolumeId"]])["Volumes"][0]
    if not old["Attachments"]:
        print("backup: no server uses the disk of this snapshot",
              file=sys.stderr)
        return 1
    place = old["Attachments"][0]
    server, device = place["InstanceId"], place["Device"]

    new = ec2.create_volume(
        SnapshotId=snapshot["SnapshotId"], VolumeType=old["VolumeType"],
        AvailabilityZone=old["AvailabilityZone"],
        TagSpecifications=as_tags("volume", tags_of(old)))["VolumeId"]
    ec2.get_waiter("volume_available").wait(VolumeIds=[new])
    print(f"The new disk {new} is ready.")

    ec2.stop_instances(InstanceIds=[server])
    ec2.get_waiter("instance_stopped").wait(InstanceIds=[server])
    ec2.detach_volume(VolumeId=old["VolumeId"], InstanceId=server)
    ec2.get_waiter("volume_available").wait(VolumeIds=[old["VolumeId"]])
    ec2.attach_volume(VolumeId=new, InstanceId=server, Device=device)
    ec2.get_waiter("volume_in_use").wait(VolumeIds=[new])
    ec2.start_instances(InstanceIds=[server])
    ec2.get_waiter("instance_running").wait(InstanceIds=[server])

    # The old disk stays, for a person to look at. It is not backed up now.
    ec2.create_tags(Resources=[old["VolumeId"]], Tags=[
        {"Key": "Backup", "Value": "no"},
        {"Key": "ReplacedBy", "Value": new}])
    print(f"{server} runs with it.")
    print(f"The old disk {old['VolumeId']} is kept.")
    return 0


# Part 4: the command
def read_options(arguments=None):
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True, metavar="COMMAND")

    def command(name, function):
        new = commands.add_parser(name, help=function.__doc__)
        new.set_defaults(function=function)
        return new

    command("create", create)
    command("list", show).add_argument(
        "--max-age", type=float, default=26, metavar="HOURS")
    cleaner = command("clean", clean)
    cleaner.add_argument("--keep", type=int, default=3, metavar="NUMBER")
    cleaner.add_argument("--yes", action="store_true", help="really delete")
    command("restore", restore).add_argument("snapshot")
    options = parser.parse_args(arguments)
    if getattr(options, "keep", 1) < 1:
        parser.error("--keep must be 1 or more: somebody may need the last one")
    return options


def main(arguments=None):
    options = read_options(arguments)
    try:
        return options.function(boto3.client("ec2"), options)
    except (BotoCoreError, ClientError) as error:
        print(f"backup: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
