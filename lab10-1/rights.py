"""Reads all policies of a role, and compares them with what it should be able to do.

Usage: rights.py reader|publisher <bucket>      (exit status 0: exactly right)
"""
import json
import re
import subprocess
import sys

role, bucket = "fees-" + sys.argv[1], sys.argv[2]
B = f"arn:aws:s3:::{bucket}"
TRIES = [  # action, resource, may the reader?, may the publisher?
    ("s3:ListBucket",        B,                             True,  False),
    ("s3:GetObject",         f"{B}/receipts/RCT-000009.txt", True,  False),
    ("s3:PutObject",         f"{B}/receipts/RCT-000009.txt", False, True),
    ("s3:GetObject",         f"{B}/staff/salaries.csv",     False, False),
    ("s3:PutObject",         f"{B}/staff/salaries.csv",     False, False),
    ("s3:DeleteObject",      f"{B}/receipts/RCT-000009.txt", False, False),
    ("s3:DeleteBucket",      B,                             False, False),
    ("s3:PutBucketPolicy",   B,                             False, False),
    ("s3:GetObject",         "arn:aws:s3:::another-bucket/receipts/a", False, False),
    ("iam:CreateUser",       "*",                           False, False),
    ("ec2:RunInstances",     "*",                           False, False),
]


def aws(*words):
    out = subprocess.run(["aws", "iam", *words, "--role-name", role, "--output", "json"],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def listed(value):
    return value if isinstance(value, list) else [value]


def matches(patterns, text, ignore_case=False):
    for p in listed(patterns):
        rule = re.escape(p).replace(r"\*", ".*").replace(r"\?", ".")
        if re.fullmatch(rule, text, re.IGNORECASE if ignore_case else 0):
            return True
    return False


def allowed(statements, action, resource):
    """The rule of IAM: no by default; Allow opens; one Deny closes for ever."""
    answer = False
    for s in statements:
        if "Action" in s:
            hit = matches(s["Action"], action, ignore_case=True)
        else:
            hit = not matches(s["NotAction"], action, ignore_case=True)
        if "Resource" in s:
            hit = hit and (resource == "*" or matches(s["Resource"], resource))
        else:
            hit = hit and not matches(s["NotResource"], resource)
        if hit and s["Effect"] == "Deny":
            return False
        answer = answer or hit
    return answer


statements = []
for name in aws("list-role-policies")["PolicyNames"]:
    document = aws("get-role-policy", "--policy-name", name)["PolicyDocument"]
    statements += listed(document["Statement"])
if aws("list-attached-role-policies")["AttachedPolicies"]:
    sys.exit(1)  # this laboratory uses its own small policies only

column = 2 if sys.argv[1] == "reader" else 3
sys.exit(any(allowed(statements, t[0], t[1]) != t[column] for t in TRIES))
