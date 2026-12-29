#!/usr/bin/env bash
# Makes one release of Noticeboard. Used by start.sh and check.sh.
# Usage: ./release.sh <version> <folder> [broken]
set -euo pipefail
version=${1:?}; folder=${2:?}; kind=${3:-good}
here=$(cd "$(dirname "$0")" && pwd)
title="School Notices"
[ "$version" = 1.0 ] || title="School Notices and Dates"
notices=/srv/noticeboard
[ "$kind" = good ] || notices=/srv/notice-board
mkdir -p "$folder/$version"
sed -e "s|^VERSION = .*|VERSION = \"$version\"|" \
    -e "s|^TITLE = .*|TITLE = \"$title\"|" \
    -e "s|^NOTICES = .*|NOTICES = Path(\"$notices\")|" \
    "$here/../lab02-2/app.py" > "$folder/$version/app.py"
