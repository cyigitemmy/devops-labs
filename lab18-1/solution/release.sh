#!/usr/bin/env bash
# Pushes the three tested images, signs them, then writes the Git tag. The tag comes last:
# if it exists, the release is complete. Usage: VERSION=1.2.3 release.sh
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose push --quiet web api worker
./scripts/guard.sh sign "$VERSION"
if git tag --points-at HEAD | grep -qxF "v$VERSION"; then
  echo "This commit is already released as v$VERSION. No new tag."; exit
fi
git -c user.name=robot -c user.email=robot@example.com \
  tag -a "v$VERSION" -m "Release $VERSION"
git push -q origin "v$VERSION"
echo "Released v$VERSION"
