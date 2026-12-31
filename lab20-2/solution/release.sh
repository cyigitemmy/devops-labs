#!/usr/bin/env bash
# Pushes the three tested images, signs them, writes the Git tag, and then tells
# production. Usage: VERSION=1.2.3 release.sh
set -euo pipefail
cd "$(dirname "$0")/.."
docker compose push --quiet web api worker
./scripts/guard.sh sign "$VERSION"
if git tag --points-at HEAD | grep -qxF "v$VERSION"; then
  echo "This commit is already released as v$VERSION. No new tag."
else
  git -c user.name=robot -c user.email=robot@example.com tag -a "v$VERSION" -m "Release $VERSION"
  git push -q origin "v$VERSION"; echo "Released v$VERSION"; fi
# Production is the repository fees-prod of the same owner. Argo CD reads it.
owner=$(git remote get-url origin | sed 's#/[^/]*$##')
trap 'rm -rf .production' EXIT; rm -rf .production
git clone --quiet --depth 1 "$owner/fees-prod.git" .production; cd .production
sed -i "s/^tag: .*/tag: \"$VERSION\"/" values/{web,api,worker}.yaml
git add values; git diff --cached --quiet && { echo "Production has $VERSION already."; exit; }
git -c user.name=robot -c user.email=robot@example.com commit --quiet -m "Fees Desk $VERSION"
git push --quiet origin HEAD:main; echo "Production knows Fees Desk $VERSION"
