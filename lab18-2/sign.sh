#!/usr/bin/env bash
# Laboratory 18.2: signs your images of one version with your key. The first time,
# it makes the key. Run it in the folder gitops.
# Usage: ./sign.sh key | ./sign.sh <version>
set -euo pipefail
keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
cosign() {
  docker run --rm --network host --user "$(id -u):$(id -g)" --volume "$keys:/keys" --workdir /keys \
    --env COSIGN_PASSWORD="$(cat "$keys/cosign_password")" \
    ghcr.io/sigstore/cosign/cosign:v3.1.7 "$@"; }
[ -d "$keys" ] || { echo "First run platform.sh."; exit 1; }
case ${1:?Usage: ./sign.sh key or ./sign.sh <version>} in
  key)
    [ ! -e "$keys/cosign.key" ] || { echo "You have a key already."; exit 1; }
    openssl rand -hex 16 | tr -d '\n' > "$keys/cosign_password"
    cosign generate-key-pair 2>/dev/null
    chmod 600 "$keys/cosign.key" "$keys/cosign_password"
    cat "$keys/cosign.pub" ;;
  *)
    for part in web api worker; do
      image=localhost:5000/fees-$part
      # Never sign a tag. A tag can point to something else tomorrow.
      digest=$(docker buildx imagetools inspect "$image:$1" --format '{{.Manifest.Digest}}')
      cosign sign --yes --key cosign.key --use-signing-config=false --tlog-upload=false \
        "$image@$digest" >"$keys/log" 2>&1 || { cat "$keys/log"; echo "NOT signed: $image:$1"; exit 1; }
      echo "signed: fees-$part $1 = ${digest:0:19}..."; done ;;
esac
