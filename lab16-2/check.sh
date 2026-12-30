#!/usr/bin/env bash
# Laboratory 16.2: tries your tool in a cloud of its own, and looks at your account.
# It changes nothing there. Run it in the folder backup.
# Usage: ./check.sh <username>         the score
#        ./check.sh <username> clean   is everything removed?
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [clean]}
export PYTHONDONTWRITEBYTECODE=1
[ -x .venv/bin/python ] || { echo "Run this in the folder backup."; exit 2; }
exec .venv/bin/python "$(dirname "$0")/check.py" "$user" "${2:-score}"
