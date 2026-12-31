#!/usr/bin/env bash
# Laboratory 17.2: builds version 1.4.0 of the API and the worker, with measurements,
# and pushes both to your registry. Usage: ./images.sh <username>
set -euo pipefail
user=${1:?Usage: ./images.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
for part in api worker; do
  cp -r "$here/app/$part" "$t/"; cp "$here/../lab08-2/solution/$part/Dockerfile" "$t/$part/"
  [ $part = api ] || [ ! -f worker.py ] || cp worker.py "$t/worker/"       # your own version
  image=localhost:5000/fees-$part:1.4.0
  docker build -q --label "school.code=$code" -t "$image" "$t/$part" >/dev/null
  docker push -q "$image"
done
