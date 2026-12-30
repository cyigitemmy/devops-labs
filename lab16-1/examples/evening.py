"""A Lambda function: stops all servers with the tag Hours=office."""
import boto3

ec2 = boto3.client("ec2")


def handler(event, context):
    pages = ec2.get_paginator("describe_instances").paginate(Filters=[
        {"Name": "tag:Hours", "Values": ["office"]},
        {"Name": "instance-state-name", "Values": ["running"]}])
    servers = [server["InstanceId"] for page in pages
               for reservation in page["Reservations"]
               for server in reservation["Instances"]]
    if servers:
        ec2.stop_instances(InstanceIds=servers)
    print(f"Stopped: {servers}")
    return {"stopped": servers}
