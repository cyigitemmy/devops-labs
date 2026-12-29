#!/usr/bin/env bash
# Laboratory 9.3: adds SonarQube to the folder ci of Laboratories 9.1 and 9.2.
# Usage, in your work folder: ../lab09-3/start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -d ci/secrets ] || { echo "There is no folder ci here. Finish Laboratory 9.2 first."; exit 1; }
[ -e ci/sonar.yaml ] && { echo "ci/sonar.yaml already exists."; exit 1; }
cp "$here/platform/sonar.yaml" ci/
: > ci/secrets/sonar_token; chmod 644 ci/secrets/sonar_token
echo "Added ci/sonar.yaml. SonarQube is not running yet."
