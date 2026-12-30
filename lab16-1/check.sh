#!/usr/bin/env bash
# Laboratory 16.1: runs your tool and compares its report with the account. It
# changes nothing. Run it in the folder waste. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
export PYTHONDONTWRITEBYTECODE=1 AWS_PAGER=""
[ -x .venv/bin/python ] || { echo "Run this in the folder waste."; exit 2; }
exec .venv/bin/python "$(dirname "$0")/check.py" "$user"
