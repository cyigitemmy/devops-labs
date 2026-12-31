#!/usr/bin/env bash
# Author's model answer, Part 5: gives Jenkins the key. Run it inside the folder ci.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sed -i "/password: \"\${robot_password}\"/r $here/jenkins-cosign.yaml" jenkins/jenkins.yaml
