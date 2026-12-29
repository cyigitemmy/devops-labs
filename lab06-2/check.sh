#!/usr/bin/env bash
# Laboratory 6.2: runs your tool against registers of its own. It changes nothing.
# Usage: ./check.sh <username> [folder]
user=${1:?Usage: ./check.sh <username> [folder]}
export PYTHONDONTWRITEBYTECODE=1
exec python3 "$(dirname "$0")/check.py" "$user" "${2:-register}"
