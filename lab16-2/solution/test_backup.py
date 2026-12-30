from datetime import UTC, datetime, timedelta

import boto3
import pytest
from moto import mock_aws

import backup

NIGHT = datetime(2027, 1, 1, 2, 0, tzinfo=UTC)


def snapshot(disk, night, state="completed"):
    return {"SnapshotId": f"{disk}-{night}", "VolumeId": disk, "State": state,
            "StartTime": NIGHT + timedelta(days=night)}


def names(snapshots):
    return sorted(s["SnapshotId"] for s in snapshots)


def test_the_newest_stay_in_any_order():
    nights = [snapshot("db", n) for n in (2, 4, 1, 3)]
    assert names(backup.to_delete(nights, 3)) == ["db-1"]


def test_every_disk_is_counted_alone():
    nights = [snapshot("db", n) for n in (1, 2, 3)] + [snapshot("web", 0)]
    assert names(backup.to_delete(nights, 2)) == ["db-1"]


def test_a_snapshot_that_failed_does_not_count():
    nights = [snapshot("db", 1), snapshot("db", 2, "error")]
    assert backup.to_delete(nights, 1) == []


@pytest.fixture
def ec2(monkeypatch):
    """A cloud that exists only during one test."""
    for name in ("AWS_PROFILE", "AWS_ENDPOINT_URL"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "eu-north-1")
    monkeypatch.setenv("AWS_CONFIG_FILE", "/dev/null")
    with mock_aws():
        yield boto3.client("ec2")


def test_nothing_is_deleted_without_yes(ec2):
    ec2.create_volume(
        AvailabilityZone="eu-north-1a", Size=1, VolumeType="gp3",
        TagSpecifications=backup.as_tags("volume", {"Backup": "daily"}))
    for _ in range(3):
        assert backup.main(["create"]) == 0
    assert backup.main(["clean", "--keep", "1"]) == 0
    assert len(backup.my_snapshots(ec2)) == 3
    assert backup.main(["clean", "--keep", "1", "--yes"]) == 0
    assert len(backup.my_snapshots(ec2)) == 1


def test_no_disk_with_the_tag_is_an_error(ec2):
    assert backup.main(["create"]) == 1


def test_a_restored_disk_takes_the_place_of_the_old_one(ec2):
    zone = "eu-north-1b"
    image = ec2.describe_images()["Images"][0]["ImageId"]
    server = ec2.run_instances(
        ImageId=image, MinCount=1, MaxCount=1,
        Placement={"AvailabilityZone": zone})["Instances"][0]["InstanceId"]
    old = ec2.create_volume(
        AvailabilityZone=zone, Size=1, VolumeType="gp3",
        TagSpecifications=backup.as_tags("volume", {"Backup": "daily"}))
    ec2.attach_volume(VolumeId=old["VolumeId"], InstanceId=server,
                      Device="/dev/sdf")
    backup.main(["create"])
    number = backup.my_snapshots(ec2)[0]["SnapshotId"]
    assert backup.main(["restore", number]) == 0
    new = next(v for v in ec2.describe_volumes()["Volumes"]
               if v.get("SnapshotId") == number)
    assert new["AvailabilityZone"] == zone
    assert new["Attachments"][0]["Device"] == "/dev/sdf"
