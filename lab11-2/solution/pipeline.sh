#!/usr/bin/env bash
# Author's model answer for Part 2: adds the stage Deploy after the stage Release.
# Run it inside the folder fees-desk.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
last=$(grep -n '^  }$' Jenkinsfile | tail -n 1 | cut -d: -f1)   # the end of stages
sed -i "$((last - 1))r $here/stage.groovy" Jenkinsfile
