#!/usr/bin/env bash
# Laboratory 15.2: adds two new versions of the program to your folder servers.
# Usage, beside the folder servers: ./start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -f servers/site.yaml ] || { echo "There is no servers/site.yaml here. Finish Laboratory 15.1 first."; exit 1; }
cp -r "$here/start/app/." servers/app/
echo "The versions 1.2 and 1.3 are in servers/app."
