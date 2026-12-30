"""A function for AWS Lambda: gives a receipt for each payment in the queue."""
import json


def handler(event, context):
    failed = []
    for record in event["Records"]:          # SQS brings several at once
        try:
            payment = json.loads(record["body"])
            print(f"receipt RCT-{payment['id']:06d} for {payment['student']}")
        except (ValueError, KeyError, TypeError):
            failed.append({"itemIdentifier": record["messageId"]})
    return {"batchItemFailures": failed}     # only these will come again
