#!/usr/bin/env bash
# Model answer to Laboratory 4.2, Parts 1 to 3. Laboratory 2.2 must be finished.
# Run it in the folder that holds "deploy".
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

# The account, and what it owns
sudo useradd --create-home --shell /bin/bash deployer
sudo chown -R deployer:deployer /opt/noticeboard

# The key
install -d -m 700 ~/.ssh
ssh-keygen -q -t ed25519 -N "" -C "noticeboard deployment" -f ~/.ssh/deploy_key
sudo install -d -m 700 -o deployer -g deployer /home/deployer/.ssh
sudo install -m 600 -o deployer -g deployer ~/.ssh/deploy_key.pub \
  /home/deployer/.ssh/authorized_keys
cat "$here/ssh_config" >> ~/.ssh/config
chmod 600 ~/.ssh/config
ssh -o StrictHostKeyChecking=accept-new noticeboard-server true

# One administrator command, and no more
cp "$here/deployer.sudo" deploy/
sudo visudo -cf deploy/deployer.sudo
sudo install -m 440 deploy/deployer.sudo /etc/sudoers.d/deployer
