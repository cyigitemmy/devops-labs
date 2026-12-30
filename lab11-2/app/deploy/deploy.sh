#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2154  # common.sh sets live and other
# Puts a version into production, first for a few users, then for all.
# If it makes errors, everybody returns to the old version.
# Usage: deploy.sh <version>        SECONDS_PER_STEP=20 MAX_ERRORS=2
set -euo pipefail
version=${1:?Usage: deploy.sh <version>}
. "$(dirname "$0")/common.sh"

now=$(docker inspect -f '{{.Config.Image}}' "fees-$live-web-1" 2>/dev/null || true)
[ "${now##*:}" != "$version" ] || { echo "$version is live already."; exit; }

# 1. Start the new version beside the old one. Nobody sees it yet.
echo "live: ${live:-nothing} ${now##*:}   new: $other $version"
app() { COLOUR=$other VERSION=$version docker compose -f app.yaml "$@"; }
if [ -n "$live" ]; then share 0; else base up -d --wait; fi
if ! app up -d --wait --wait-timeout 120 ||
   ! app exec -T web wget -q -O /dev/null http://127.0.0.1:8080/; then
  app logs --tail 20; app down
  note "REFUSED      $version  it did not start; no user has seen it"; exit 1
fi

# 2. The first version of all has nothing beside it.
if [ -z "$live" ]; then
  share 100
  echo "$other" > "$PROD/live"; note "LIVE         $version  $other, first version"; exit
fi

# 3. Give it more and more traffic, and count its errors.
since=$(date -u +%FT%TZ)
errors() { base logs --no-log-prefix --since "$since" balancer 2>/dev/null |
  awk -v c="$other" '$1 == c {n++; if ($2 >= 500) bad++}
    END {print n+0, bad+0}'; }
for percent in 10 50 100; do
  share "$percent"
  for ((s = 0; s < ${SECONDS_PER_STEP:-20}; s += 2)); do
    sleep 2; read -r all bad < <(errors)
    if [ "$bad" -gt "${MAX_ERRORS:-2}" ]; then
      share 0
      app logs web | grep ERROR | sort -u || true; app down
      note "ROLLED BACK  $version  $bad errors in $all requests, at $percent%"
      exit 1
    fi
  done
  echo "$percent%: $all requests to the new version, $bad errors"
done
[ "$all" -ge 20 ] || echo "WARNING: $all requests are too few to judge a version."

# 4. The old version keeps running, so that rollback.sh needs one second.
echo "$other" > "$PROD/live"
note "LIVE         $version  $other"
