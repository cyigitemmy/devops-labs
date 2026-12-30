#!/usr/bin/env python3
"""Finds things in an AWS account that cost money and serve nobody.

It only reads. What is deleted is the decision of a person.
"""
import argparse
import json
import re
import sys
from datetime import UTC, datetime, timedelta
from pathlib import Path

import boto3
from botocore.exceptions import BotoCoreError, ClientError

PRICES = json.loads(Path(__file__).with_name("prices.json").read_text())


# Part 1: decisions. No function here speaks to the cloud.
def tag(thing, key, default=""):
    """The value of one tag. AWS gives tags as a list of pairs."""
    for pair in thing.get("Tags", []):
        if pair["Key"] == key:
            return pair["Value"]
    return default


def disk_price(volume):
    """What a disk costs in one month."""
    return volume["Size"] * PRICES[volume["VolumeType"]]


def judge_volume(volume, limit):
    """Why is this disk waste? None, if it is not."""
    if volume["State"] == "available" and volume["CreateTime"] < limit:
        return "no server uses it"
    return None


def judge_address(address):
    if not address.get("AssociationId"):
        return "no server uses it"
    return None


def stopped_since(server):
    """The time stands in a text: 'User initiated (2026-12-30 21:44:45 UTC)'"""
    found = re.search(r"\((\S+ \S+) (?:UTC|GMT)\)",
                      server.get("StateTransitionReason", ""))
    if not found:
        return None
    return datetime.fromisoformat(found[1]).replace(tzinfo=UTC)


def judge_server(server, limit):
    since = stopped_since(server)
    if server["State"]["Name"] == "stopped" and since and since < limit:
        return f"stopped {since:%Y-%m-%d}"
    return None


def judge_snapshot(snapshot, volume_ids, used_by_images, limit):
    if (snapshot["VolumeId"] not in volume_ids
            and snapshot["SnapshotId"] not in used_by_images
            and snapshot["StartTime"] < limit):
        return "its disk is gone"
    return None


# Part 2: questions to the cloud
def ask(ec2, operation, key, **options):
    """All pages of one list, as one stream."""
    for page in ec2.get_paginator(operation).paginate(**options):
        yield from page[key]


def look(region, limit):
    """Everything in one region that is waste."""
    ec2 = boto3.client("ec2", region_name=region)
    volumes = {volume["VolumeId"]: volume
               for volume in ask(ec2, "describe_volumes", "Volumes")}
    images = ask(ec2, "describe_images", "Images", Owners=["self"])
    used = {disk["Ebs"]["SnapshotId"] for image in images
            for disk in image["BlockDeviceMappings"]
            if "SnapshotId" in disk.get("Ebs", {})}

    found = []

    def report(kind, thing, number, reason, price):
        if reason and tag(thing, "Keep") != "yes":
            found.append({"region": region, "kind": kind, "id": number,
                          "name": tag(thing, "Name", "-"), "reason": reason,
                          "usd_per_month": round(price, 2)})

    for volume in volumes.values():
        report("disk", volume, volume["VolumeId"],
               judge_volume(volume, limit), disk_price(volume))
    for address in ec2.describe_addresses()["Addresses"]:
        report("address", address, address["PublicIp"],
               judge_address(address), PRICES["address"])
    for reservation in ask(ec2, "describe_instances", "Reservations"):
        for server in reservation["Instances"]:
            disks = [volumes[d["Ebs"]["VolumeId"]]
                     for d in server["BlockDeviceMappings"]]
            report("server", server, server["InstanceId"],
                   judge_server(server, limit), sum(map(disk_price, disks)))
    for snapshot in ask(ec2, "describe_snapshots", "Snapshots",
                        OwnerIds=["self"]):
        report("snapshot", snapshot, snapshot["SnapshotId"],
               judge_snapshot(snapshot, volumes, used, limit),
               snapshot["VolumeSize"] * PRICES["snapshot"])
    return found


# Part 3: the command
def read_options(arguments=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("regions", nargs="+", help="for example eu-north-1")
    parser.add_argument("--older-than", type=int, default=14, metavar="DAYS",
                        help="leave younger things alone (default: 14)")
    parser.add_argument("--now", type=datetime.fromisoformat, metavar="DATE",
                        help="pretend that today is this day (for tests)")
    parser.add_argument("--json", action="store_true",
                        help="for other programs")
    parser.add_argument("--max", type=float, metavar="USD",
                        help="exit with 1 if the waste costs more in a month")
    return parser.parse_args(arguments)


def main(arguments=None):
    options = read_options(arguments)
    now = options.now or datetime.now(UTC)
    limit = now.replace(tzinfo=UTC) - timedelta(days=options.older_than)
    try:
        found = [thing for region in options.regions
                 for thing in look(region, limit)]
    except (BotoCoreError, ClientError) as error:
        print(f"waste: {error}", file=sys.stderr)
        return 2
    found.sort(key=lambda thing: -thing["usd_per_month"])
    total = round(sum(thing["usd_per_month"] for thing in found), 2)
    if options.json:
        print(json.dumps(found, indent=2))
    else:
        for t in found:
            print(f"{t['usd_per_month']:>6.2f} {t['region']:<11}{t['kind']:<9}"
                  f"{t['id']:<23}{t['name']:<10}{t['reason']}")
        print(f"{total:>6.2f} USD in a month, for {len(found)} things")
    return int(options.max is not None and total > options.max)


if __name__ == "__main__":
    sys.exit(main())
