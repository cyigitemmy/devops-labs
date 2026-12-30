#!/usr/bin/env bash
# Laboratory 16.2: makes the folder backup, with a virtual environment, and two small
# servers with their data disks and old snapshots. Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ ! -e backup ] || { echo "The folder backup exists already."; exit 1; }
AWS_PAGER="" aws sts get-caller-identity --query Arn --output text ||
  { echo "The cloud does not answer. See Part 1."; exit 1; }
mkdir backup
cp "$here"/start/* backup/
python3 -m venv backup/.venv
backup/.venv/bin/pip install -q --disable-pip-version-check -r backup/requirements.txt
backup/.venv/bin/python "$here/account.py" "$user"
echo "Now type: cd backup && source .venv/bin/activate"
