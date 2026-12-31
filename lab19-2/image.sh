#!/usr/bin/env bash
# Laboratory 19.2: builds the image for the backup, with pg_dump and restic, and signs it
# if you have a key from Laboratory 18.2. Usage: ./image.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
image=localhost:5000/fees-backup
docker build -q -t $image:1.0 - < "$here/Dockerfile" >/dev/null; docker push -q $image:1.0
[ -e "$keys/cosign.key" ] || exit 0
digest=$(docker buildx imagetools inspect $image:1.0 --format '{{.Manifest.Digest}}')
docker run --rm --network host --user "$(id -u):$(id -g)" --volume "$keys:/keys" --workdir /keys \
  --env COSIGN_PASSWORD="$(cat "$keys/cosign_password")" ghcr.io/sigstore/cosign/cosign:v3.1.7 \
  sign --yes --key cosign.key --use-signing-config=false --tlog-upload=false $image@"$digest" \
  >/dev/null 2>&1 && echo "signed: fees-backup 1.0"
