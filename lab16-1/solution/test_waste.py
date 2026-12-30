from datetime import UTC, datetime

import boto3
import pytest
from moto import mock_aws

import waste

LIMIT = datetime(2027, 1, 15, tzinfo=UTC)
OLD = datetime(2026, 6, 1, tzinfo=UTC)
NEW = datetime(2027, 1, 20, tzinfo=UTC)


@pytest.mark.parametrize("state, made, is_waste", [
    ("available", OLD, True),
    ("available", NEW, False),          # somebody may be working with it
    ("in-use", OLD, False),
])
def test_a_disk_without_a_server_is_waste(state, made, is_waste):
    volume = {"State": state, "CreateTime": made}
    assert bool(waste.judge_volume(volume, LIMIT)) == is_waste


def test_the_day_of_the_stop_is_found_in_the_text():
    text = "User initiated (2026-12-30 21:44:45 UTC)"
    assert waste.stopped_since({"StateTransitionReason": text}).day == 30
    assert waste.stopped_since({"StateTransitionReason": ""}) is None


def test_a_snapshot_of_an_image_is_not_waste():
    snapshot = {"SnapshotId": "snap-1", "VolumeId": "vol-1", "StartTime": OLD}
    assert waste.judge_snapshot(snapshot, set(), set(), LIMIT)
    assert not waste.judge_snapshot(snapshot, set(), {"snap-1"}, LIMIT)
    assert not waste.judge_snapshot(snapshot, {"vol-1"}, set(), LIMIT)


def test_an_address_in_use_is_not_waste():
    assert waste.judge_address({"PublicIp": "203.0.113.7"})
    assert not waste.judge_address({"AssociationId": "eipassoc-1"})


@pytest.fixture
def ec2(monkeypatch):
    """A cloud that exists only during one test."""
    for name in ("AWS_PROFILE", "AWS_ENDPOINT_URL"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("AWS_CONFIG_FILE", "/dev/null")
    with mock_aws():
        yield boto3.client("ec2", region_name="eu-north-1")


def test_a_disk_with_the_tag_keep_is_left_alone(ec2):
    for value in ("yes", "no"):
        ec2.create_volume(
            AvailabilityZone="eu-north-1a", Size=10, VolumeType="gp3",
            TagSpecifications=[{"ResourceType": "volume", "Tags": [
                {"Key": "Keep", "Value": value}]}])
    later = datetime(2099, 1, 1, tzinfo=UTC)
    disks = [t for t in waste.look("eu-north-1", later) if t["kind"] == "disk"]
    assert [disk["usd_per_month"] for disk in disks] == [0.8]
