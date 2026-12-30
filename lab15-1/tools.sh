#!/usr/bin/env bash
# Installs Ansible and ansible-lint for all users of this machine, in a
# Python environment of their own (Section 6.9).
set -euo pipefail
# Ansible 15 needs Python 3.13. Ubuntu 24.04 has 3.12, and takes Ansible 14.
if python3 -c 'import sys; sys.exit(sys.version_info < (3, 13))'
then ansible=15.1.0; else ansible=14.7.0; fi
sudo python3 -m venv /opt/ansible
sudo /opt/ansible/bin/pip install -q "ansible==$ansible" \
  ansible-lint==26.11.1 'cryptography<50'
for program in ansible ansible-{config,doc,inventory,lint,playbook,vault}; do
  sudo ln -sf "/opt/ansible/bin/$program" /usr/local/bin/; done
ansible --version | head -n 1
