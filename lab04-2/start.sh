#!/usr/bin/env bash
# Laboratory 4.2: creates three releases of Noticeboard for you to deploy.
# Usage: ./start.sh [folder]
set -euo pipefail
dir=${1:-deploy}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
"$here/release.sh" 1.0 "$dir/releases"
"$here/release.sh" 1.1 "$dir/releases"
"$here/release.sh" 1.2 "$dir/releases" broken
echo "Releases 1.0, 1.1 and 1.2 are in the folder $dir/releases."
