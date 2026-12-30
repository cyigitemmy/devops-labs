"""How many running servers have no owner, and are older than a week?
It works in a cloud of its own (Moto), so you can break nothing."""
import os
from datetime import datetime, timedelta

import boto3
from moto import mock_aws

os.environ.pop("AWS_PROFILE", None)      # Moto catches only the real AWS
mock = mock_aws()
mock.start()
ec2 = boto3.client("ec2", region_name="eu-north-1",
                   aws_access_key_id="test", aws_secret_access_key="test")
image = ec2.describe_images()["Images"][0]["ImageId"]
for owner in ("ada", None, None):
    pairs = [{"Key": "Owner", "Value": owner}] if owner else []
    pairs.append({"Key": "Lab", "Value": "16"})
    ec2.run_instances(
        ImageId=image, MinCount=1, MaxCount=1,
        TagSpecifications=[{"ResourceType": "instance", "Tags": pairs}])
ec2.run_instances(ImageId=image, MinCount=1, MaxCount=1)     # no tag at all

# From here on it is your program. The right answer is 3.
next_month = datetime.now() + timedelta(days=30)
limit = next_month - timedelta(days=7)
found = 0
for server in ec2.describe_instances()["Reservations"][0]["Instances"]:
    if server["LaunchTime"] < limit:
        owners = [t["Value"] for t in server["Tags"] if t["Key"] == "Owner"]
        if not owners:
            found += 1
print(f"{found} servers have no owner")
