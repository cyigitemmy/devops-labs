"""A number of our own, and an alarm for it, in Amazon CloudWatch."""
import boto3

watch = boto3.client("cloudwatch")
place = {"Namespace": "FeesDesk", "MetricName": "ReceiptsWaiting"}
watch.put_metric_data(Namespace=place["Namespace"], MetricData=[
    {"MetricName": place["MetricName"], "Value": 7, "Unit": "Count"}])
watch.put_metric_alarm(
    AlarmName="receipts-waiting", **place, Statistic="Maximum",
    ComparisonOperator="GreaterThanThreshold", Threshold=0,
    Period=60, EvaluationPeriods=3,          # three minutes, one after another
    TreatMissingData="breaching",            # silence is a bad sign, too
    AlarmActions=["arn:aws:sns:eu-north-1:123456789012:team"])
for alarm in watch.describe_alarms()["MetricAlarms"]:
    print(alarm["AlarmName"], alarm["Threshold"], alarm["TreatMissingData"])
