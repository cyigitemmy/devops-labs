#!/usr/bin/env bash
# Builds the three versions of Fees Desk that Laboratory 11.2 made, if your
# registry does not have them: 1.3.0, 1.3.1 (with its fault) and 1.3.2.
# Usage: ./images.sh <username>
set -euo pipefail
user=${1:?Usage: ./images.sh <username>}
labs=$(cd "$(dirname "$0")/.." && pwd)
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
docker start registry >/dev/null 2>&1 || docker run -d --name registry \
  -p 127.0.0.1:5000:5000 -v registry-data:/var/lib/registry registry:3 >/dev/null
for _ in {1..30}; do curl --noproxy '*' -fsS -o /dev/null http://localhost:5000/v2/ 2>/dev/null && break; sleep 1; done
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
cp -r "$labs/fees-desk" "$t/app"
cp -r "$labs/lab08-2/solution/." "$labs/lab09-1/app/." "$t/app/"; cp "$labs/lab11-2/app/web/server.js" "$t/app/web/"
cd "$t/app"
for version in 1.3.0 1.3.1 1.3.2; do
  [ $version = 1.3.1 ] && "$labs/lab11-2/solution/change.sh" search
  [ $version = 1.3.2 ] && "$labs/lab11-2/solution/change.sh" repair
  for part in web api worker; do
    image=localhost:5000/fees-$part:$version
    if docker pull -q "$image" >/dev/null 2>&1; then echo "$image is there"; continue; fi
    docker build -q --label "school.code=$code" -t "$image" "$part" >/dev/null
    docker push -q "$image"
  done
done
