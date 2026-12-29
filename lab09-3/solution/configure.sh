#!/usr/bin/env bash
# Author's model answer, Part 3: adds SonarQube to jenkins/jenkins.yaml.
# Run it inside the folder ci.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sed -i "/password: \"\${robot_password}\"/r $here/jenkins-token.yaml" jenkins/jenkins.yaml
cat "$here/jenkins-sonar.yaml" >> jenkins/jenkins.yaml
