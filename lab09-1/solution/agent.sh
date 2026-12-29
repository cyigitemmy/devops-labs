#!/usr/bin/env bash
# Author's model answer: prepares this machine as the build agent, as in Part 2.
# Run it inside the folder ci.
set -euo pipefail
id jenkins >/dev/null 2>&1 || sudo useradd -m -s /bin/bash jenkins
sudo usermod -aG docker jenkins
sudo install -d -m 700 -o jenkins -g jenkins /home/jenkins/.ssh
sudo install -m 600 -o jenkins -g jenkins secrets/agent_key.pub /home/jenkins/.ssh/authorized_keys
grep -q ' gitea' /etc/hosts || echo '127.0.0.1 gitea jenkins sonarqube' | sudo tee -a /etc/hosts >/dev/null
