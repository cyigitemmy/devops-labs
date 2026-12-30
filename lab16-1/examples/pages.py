"""One question, or all pages? In a cloud that exists only in this program."""
import os

import boto3
from moto import mock_aws

os.environ.pop("AWS_PROFILE", None)      # Moto catches only the real AWS

with mock_aws():
    s3 = boto3.client("s3", region_name="us-east-1",
                      aws_access_key_id="test", aws_secret_access_key="test")
    s3.create_bucket(Bucket="receipts")
    for number in range(1200):
        s3.put_object(Bucket="receipts", Key=f"RCT-{number:06d}.txt")

    answer = s3.list_objects_v2(Bucket="receipts")
    print("one question:", len(answer["Contents"]), "receipts.",
          "Is there more?", answer["IsTruncated"])

    pages = s3.get_paginator("list_objects_v2").paginate(Bucket="receipts")
    print("all pages:   ", sum(len(page["Contents"]) for page in pages))
