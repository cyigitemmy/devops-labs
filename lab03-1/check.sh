#!/usr/bin/env bash
# Laboratory 3.1: checks your subnet plan. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
exec python3 "$(dirname "$0")/check.py" "$user" --check "${2:-network}"
