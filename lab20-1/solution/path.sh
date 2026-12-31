#!/usr/bin/env bash
# The steps of the path. Jenkins calls them for every service (vars/service.groovy).
# Usage: path.sh version | check | build | scan | release   (with NAME and VERSION)
set -euo pipefail
registry=localhost:5000; production=http://gitea:3000/USERNAME/fees-prod.git
image=$registry/${NAME:-}

run() { docker run --rm --user "$(id -u):$(id -g)" --volume "$PWD:/src" --workdir /src "$@"; }
gitleaks() {
  run ghcr.io/gitleaks/gitleaks@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f "$@"; }
trivy() {
  mkdir -p "$HOME/.cache/trivy"
  run --volume "$HOME/.cache/trivy:/cache" --env TRIVY_CACHE_DIR=/cache --env TRIVY_SKIP_VERSION_CHECK=true \
    aquasec/trivy@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 "$@"; }
cosign() {
  run --network host --env COSIGN_PRIVATE_KEY --env COSIGN_PASSWORD \
    ghcr.io/sigstore/cosign/cosign@sha256:14c59b6bf8c81a92558aef3628978860e0ca4997797cff8d1bb363d61266134d "$@"; }

case ${1:-} in
  version)              # 1.1, 1.2, 1.3 ...: one for each commit
    echo "1.$(git rev-list --count HEAD)" ;;
  check)                # who owns it? and no secrets in the history
    for word in owner description; do
      grep -qE "^$word: .{2,}" service.yaml || { echo "service.yaml has no $word."; exit 1; }; done
    gitleaks git --log-opts=HEAD --redact --no-banner --no-color . ;;
  build)                # the Dockerfile tests before it builds
    docker build --quiet --pull=false --label "org.opencontainers.image.revision=$(git rev-parse HEAD)" \
      --tag "$image:$VERSION" . ;;
  scan)
    trap 'rm -f image.tar' EXIT; docker save --output image.tar "$image:$VERSION"
    trivy image --quiet --input image.tar --scanners vuln --ignore-unfixed --severity CRITICAL --exit-code 1 ;;
  release)
    docker push --quiet "$image:$VERSION"
    digest=$(docker buildx imagetools inspect "$image:$VERSION" --format '{{.Manifest.Digest}}')
    cosign sign --yes --key env://COSIGN_PRIVATE_KEY --use-signing-config=false --tlog-upload=false "$image@$digest"
    # Tell production: one file for each service. Argo CD does the rest.
    trap 'rm -rf .path/production' EXIT; rm -rf .path/production
    git clone --quiet --depth 1 "$production" .path/production
    { echo "# Written by the path. Change service.yaml in the repository $NAME."
      cat service.yaml
      echo "image: registry.local/$NAME"
      echo "tag: \"$VERSION\""; } > ".path/production/services/$NAME.yaml"
    cd .path/production; git add services
    git diff --cached --quiet && { echo "Production has it already."; exit; }
    git -c user.name=robot -c user.email=robot@example.com \
      commit --quiet -m "$NAME $VERSION"
    git push --quiet origin HEAD:main
    echo "Production knows $NAME $VERSION" ;;
  *) echo "Usage: path.sh version | check | build | scan | release"; exit 1 ;;
esac
