#!/usr/bin/env bash
# Laboratory 18.1: asks Jenkins, Gitea and the registry. It changes nothing.
# Run it in the folder ci. Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
export no_proxy=gitea,jenkins,127.0.0.1,localhost
exec python3 "$(dirname "$0")/check.py" "$user"
