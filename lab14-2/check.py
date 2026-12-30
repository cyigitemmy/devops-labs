"""Compares the description in this folder, its state and the cloud. It changes nothing."""
import json
import os
import subprocess
import sys
from pathlib import Path

user, begin, mode = sys.argv[1:4]
old = Path(__file__).resolve().parent.parent / "lab10-2" / "check.sh"
os.environ["AWS_PAGER"] = ""
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def aws(*words):
    done = run("aws", *words, "--output", "json")
    return json.loads(done.stdout or "{}") if done.returncode == 0 else {}


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


if mode == "clean":
    left = run(str(old), user, "clean")
    buckets = [b["Name"] for b in aws("s3api", "list-buckets").get("Buckets", []) if b["Name"].startswith(begin)]
    if left.returncode or buckets:
        sys.exit((left.stdout + left.stderr).strip() + " " + " ".join(buckets))
    print(f"Nothing of {user} is left in this region, and the bucket is gone.")
    sys.exit(0)

try:
    backend = json.loads(Path(".terraform/terraform.tfstate").read_text())["backend"]
except (OSError, KeyError):
    backend = {"type": "local", "config": {}}
place = backend["config"]
bucket = place.get("bucket") or ""
state = aws("s3api", "head-object", "--bucket", bucket, "--key", place.get("key") or "-") if bucket else {}
if backend["type"] != "s3" or not bucket.startswith(begin) or not state:
    print(f"There is no state of this folder in a bucket that begins with {begin}. Do Parts 1 and 2.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

known = run("terraform", "state", "list").stdout.split()
network = run(str(old), user)
plan = run("terraform", "plan", "-input=false", "-lock=false", "-detailed-exitcode", "-no-color")
local = Path("terraform.tfstate")


def door_guard():
    return {"aws_vpc_security_group_rules_exclusive.web", "aws_vpc_security_group_rules_exclusive.db"} <= set(known)


def bucket_is_safe():
    closed = aws("s3api", "get-public-access-block", "--bucket", bucket).get("PublicAccessBlockConfiguration", {})
    return (aws("s3api", "get-bucket-versioning", "--bucket", bucket).get("Status") == "Enabled"
            and len(closed) == 4 and all(closed.values()))


check(4, "the network and the servers are right (checker of Laboratory 10.2)", network.returncode == 0)
for line in network.stdout.splitlines():
    if line.startswith("FAIL"):
        print("      " + line)
check(2, "the plan has nothing to do: description and cloud agree", plan.returncode == 0)
check(1, "the state lies in the bucket, and not in this folder",
      len(known) >= 15 and not (local.exists() and '"mode"' in local.read_text()))
check(1, "the bucket keeps old versions, and is closed to the public", bucket_is_safe())
check(1, "two people cannot change the network at the same time", place.get("use_lockfile") is True)
check(1, "a door that somebody opens by hand would be noticed", door_guard())
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
