#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2154  # common.sh sets live and other
# Sends everybody to the version that was live before. A second call goes back.
# Usage: rollback.sh
set -euo pipefail
. "$(dirname "$0")/common.sh"
[ -n "$live" ] || { echo "Nothing is live."; exit 1; }
version=$(docker inspect -f '{{.Config.Image}}' "fees-$other-web-1" 2>/dev/null) ||
  { echo "There is no version before this one."; exit 1; }
share 100
echo "$other" > "$PROD/live"
note "BY HAND      ${version##*:}  $other"
