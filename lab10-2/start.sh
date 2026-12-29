#!/usr/bin/env bash
# Laboratory 10.2: writes your starting files. Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
[ -e network ] && { echo "The folder network already exists. Move it away first."; exit 1; }
number=$(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000))
mkdir network; cd network
cat > ids.env <<T
# Your own values. Each new ID is added below, so that nothing is lost.
export AWS_PAGER=""
NET=10.$((number % 200 + 20))
TAGS="{Key=Project,Value=fees-desk},{Key=Owner,Value=$user}"
T
cat > web.sh <<T
#!/bin/bash
# AWS runs this file as root, once, when the web server starts for the first time.
set -eu
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y nginx
echo '<h1>Fees Desk</h1><p>School code: SCH-$(printf '%04d' $number)</p>' \\
  > /var/www/html/index.html
T
cat > db.sh <<'T'
#!/bin/bash
# In place of a database: a small server on the port of PostgreSQL.
mkdir -p /srv/db && cd /srv/db
echo "Here the database would answer." > index.html
nohup python3 -m http.server 5432 > /var/log/db.log 2>&1 &
T
echo "Ready in the folder network. Your network is 10.$((number % 200 + 20)).0.0/16."
