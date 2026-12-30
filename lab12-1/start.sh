#!/usr/bin/env bash
# Laboratory 12.1: writes your starting files into the folder k8s.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e k8s ] && { echo "The folder k8s already exists. Move it away first."; exit 1; }
for version in 1.3.0 1.3.2; do for part in web api worker; do
  curl --noproxy '*' -fsS -o /dev/null -m 10 -H 'Accept: application/vnd.oci.image.index.v1+json' \
    -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' \
    -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
    "http://localhost:5000/v2/fees-$part/manifests/$version" 2>/dev/null ||
    { echo "Your registry has no fees-$part:$version. Run images.sh first (Part 1)."; exit 1; }
done; done
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
cp -r "$here/start" k8s
sed -i "s/SCH-0000/$code/" k8s/config.yaml
echo "Ready in the folder k8s. Your school code is $code."
