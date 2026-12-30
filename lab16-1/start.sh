#!/usr/bin/env bash
# Laboratory 16.1: makes the folder waste, with a virtual environment, and fills
# the training cloud with the things of a small company. Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
export AWS_PAGER=""
[ ! -e waste ] || { echo "The folder waste exists already."; exit 1; }
who=$(aws sts get-caller-identity --query Arn --output text) ||
  { echo "The training cloud does not answer. See Part 1."; exit 1; }
mkdir waste
cp "$here"/start/* waste/
cat > waste/trust.json <<T
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": "$who" },
    "Action": "sts:AssumeRole"
  }]
}
T
python3 -m venv waste/.venv
waste/.venv/bin/pip install -q --disable-pip-version-check -r waste/requirements.txt
waste/.venv/bin/python "$here/account.py" "$user"
echo "Now type: cd waste && source .venv/bin/activate"
