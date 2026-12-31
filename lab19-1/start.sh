#!/usr/bin/env bash
# Laboratory 19.1: puts your starting files into the new folder reliability.
# Run it in the folder prod. Usage: ./start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -f monitoring/rules.yaml ] || { echo "Do Laboratory 17.2 first, or run platform.sh."; exit 1; }
[ ! -e reliability ] || { echo "The folder reliability exists already."; exit 1; }
mkdir -p reliability/reports; cp "$here"/start/* reliability/
echo "Ready in the folder reliability: $(cd reliability && echo *)"
