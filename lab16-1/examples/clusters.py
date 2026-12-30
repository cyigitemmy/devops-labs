"""Every EKS cluster of a region, with its version and state."""
import boto3

eks = boto3.client("eks")
for page in eks.get_paginator("list_clusters").paginate():
    for name in page["clusters"]:
        cluster = eks.describe_cluster(name=name)["cluster"]
        print(f"{name:<12} {cluster['version']:<6} {cluster['status']:<9} "
              f"{cluster['endpoint']}")
