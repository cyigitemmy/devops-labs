#!/usr/bin/env bash
# Model answer to Laboratory 7.2, Part 4. Run it in "work".
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
. ./nexus.env
version=$(git -C fee-rules describe --tags | sed 's/^v//')
mvn -B -q -s "$here/settings.xml" \
  org.apache.maven.plugins:maven-deploy-plugin:3.1.4:deploy-file \
  -DrepositoryId=fees -Durl="$NEXUS_URL/repository/fees-maven" \
  -Dfile="fee-rules/release/fee-rules-$version.jar" -DpomFile=fee-rules/java/pom.xml
NPM_AUTH=$(printf 'publisher:%s' "$PUBLISHER_PASSWORD" | base64 -w0); export NPM_AUTH
echo "//${NEXUS_URL#*//}/repository/fees-npm/:_auth=\${NPM_AUTH}" > npmrc
npm publish --userconfig npmrc --registry "$NEXUS_URL/repository/fees-npm/" \
  "./fee-rules/release/feesdesk-fee-rules-$version.tgz"
