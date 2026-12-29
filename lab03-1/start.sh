#!/usr/bin/env bash
# Laboratory 3.1: creates your network, the list of needs and empty answer files.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-network}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
mkdir -p "$dir"
python3 "$here/check.py" "$user" --make "$dir"
echo "Your network plan starts in the folder $dir."
