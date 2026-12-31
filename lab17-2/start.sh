#!/usr/bin/env bash
# Laboratory 17.2: puts your starting files into the folder monitoring of
# Laboratory 17.1. Run it in the folder prod.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -f monitoring/values.yaml ] || { echo "Do Laboratory 17.1 first, and run this in the folder prod."; exit 1; }
[ ! -e monitoring/rules.yaml ] || { echo "The files are there already."; exit 1; }
cp "$here"/start/* monitoring/
echo "New in the folder monitoring: $(cd "$here/start" && echo *)"
