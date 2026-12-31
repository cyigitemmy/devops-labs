#!/usr/bin/env bash
# The guards of this project. Jenkins calls them, and so can you, on your machine.
# Usage: guard.sh staged | secrets | libraries | images <version> | sign <version>
set -euo pipefail
cd "$(dirname "$0")/.."
parts=(web api worker); registry=localhost:5000

# A guard is also a program from the internet. We name it by its digest, so that
# nobody can put another one in its place.
run() { docker run --rm --user "$(id -u):$(id -g)" --volume "$PWD:/src" --workdir /src "$@"; }
gitleaks() {
  run ghcr.io/gitleaks/gitleaks@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f "$@"; }
trivy() {
  mkdir -p "$HOME/.cache/trivy"
  run --volume "$HOME/.cache/trivy:/cache" --env TRIVY_CACHE_DIR=/cache \
    --env TRIVY_SKIP_VERSION_CHECK=true \
    aquasec/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 "$@"; }
cosign() {              # the key comes from the environment, and is never written down
  run --network host --env COSIGN_PRIVATE_KEY --env COSIGN_PASSWORD \
    ghcr.io/sigstore/cosign/cosign@sha256:14c59b6bf8c81a92558aef3628978860e0ca4997797cff8d1bb363d61266134d "$@"; }

case ${1:-} in
  staged)               # only what is about to be committed
    gitleaks git --pre-commit --staged --redact --no-banner --no-color . ;;
  secrets)              # every commit that leads to this one
    gitleaks git --log-opts=HEAD --redact --no-banner --no-color --verbose . ;;
  libraries)            # what we have chosen ourselves
    trivy fs --quiet --offline-scan --scanners vuln --ignore-unfixed \
      --severity HIGH,CRITICAL --exit-code 1 . ;;
  images)               # and what came with the base images
    trap 'rm -f image.tar' EXIT
    for part in "${parts[@]}"; do
      docker save --output image.tar "$registry/fees-$part:${2:?Which version?}"
      trivy image --quiet --input image.tar --scanners vuln --ignore-unfixed \
        --severity CRITICAL --exit-code 1; done ;;
  sign)                 # after the push: a signature, and a list of the contents
    trap 'rm -f image.tar sbom.json' EXIT
    for part in "${parts[@]}"; do
      name=$registry/fees-$part
      digest=$(docker buildx imagetools inspect "$name:${2:?Which version?}" \
        --format '{{.Manifest.Digest}}')
      docker save --output image.tar "$name:$2"
      trivy image --quiet --input image.tar --format cyclonedx --output sbom.json
      offline=(--yes --key env://COSIGN_PRIVATE_KEY
        --use-signing-config=false --tlog-upload=false)
      cosign sign "${offline[@]}" "$name@$digest"
      cosign attest "${offline[@]}" --type cyclonedx --predicate sbom.json "$name@$digest"
      echo "signed: fees-$part $2 $digest"; done ;;
  *) echo "Usage: guard.sh staged | secrets | libraries | images <version> | sign <version>"
    exit 1 ;;
esac
