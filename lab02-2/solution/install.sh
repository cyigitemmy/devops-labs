#!/usr/bin/env bash
# Model answer to Laboratory 2.2. Run it in the folder that holds "noticeboard".
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

# Accounts
sudo useradd --system --home-dir /nonexistent \
  --shell /usr/sbin/nologin noticeboard
sudo groupadd editors
sudo usermod -aG editors "$USER"

# The program, its settings and its secret
sudo install -d -m 755 /opt/noticeboard/releases/1.0 /etc/noticeboard
sudo install -m 644 noticeboard/app.py /opt/noticeboard/releases/1.0/
sudo ln -s releases/1.0 /opt/noticeboard/current
sudo install -m 644 noticeboard/settings.env /etc/noticeboard/
sudo install -m 600 noticeboard/staff-token /etc/noticeboard/

# The shared folder
sudo mkdir /srv/noticeboard
sudo chgrp editors /srv/noticeboard
sudo chmod 2775 /srv/noticeboard

# The service
sudo install -m 644 "$here/noticeboard.service" /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now noticeboard
