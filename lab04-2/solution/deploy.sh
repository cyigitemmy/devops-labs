#!/usr/bin/env bash
# Deploys one release of Noticeboard and checks that it works.
# If it does not, the script returns to the previous release.
# Usage: ./deploy.sh <version>
set -euo pipefail

version=${1:?Usage: ./deploy.sh <version>}
server=noticeboard-server
base=/opt/noticeboard
health=http://127.0.0.1:8090/health
release=$(cd "$(dirname "$0")" && pwd)/releases/$version

fail()   { echo "ERROR: $*" >&2; exit 1; }
remote() { ssh -o BatchMode=yes "$server" "$@"; }

activate() {  # activate <version>: switch the link in one step, then restart
  remote "ln -sfn releases/$1 $base/next &&
          mv -T $base/next $base/current &&
          sudo systemctl restart noticeboard.service"
}

healthy() {  # healthy <version>: wait up to 10 seconds for the right answer
  local answer
  for _ in {1..10}; do
    answer=$(remote "curl -fsS -m 2 $health" 2>/dev/null) &&
      [[ $answer == *"\"version\": \"$1\""* ]] && return 0
    sleep 1
  done
  return 1
}

# 1. Check everything before changing anything
[[ $version =~ ^[0-9]+\.[0-9]+$ ]] || fail "a version looks like 1.1"
[ -f "$release/app.py" ] || fail "there is no release $version"
previous=$(remote "readlink $base/current") || fail "cannot read $server"
previous=${previous#releases/}
if [ "$version" = "$previous" ]; then
  echo "Release $version is already the current one."; exit 0
fi

# 2. Copy the release beside the old one. Nothing uses it yet.
remote "mkdir -p $base/releases/$version"
scp -q -o BatchMode=yes "$release/app.py" "$server:$base/releases/$version/"

# 3. Switch, then trust only what the service itself reports
echo "Switching from $previous to $version ..."
if activate "$version" && healthy "$version"; then
  echo "Release $version is live and healthy."; exit 0
fi

# 4. Go back, and make sure that going back worked
echo "Release $version is not healthy. Returning to $previous ..." >&2
if activate "$previous" && healthy "$previous"; then
  fail "release $version was not deployed; $previous is live again"
fi
fail "release $previous is not healthy either; the service needs help NOW"
