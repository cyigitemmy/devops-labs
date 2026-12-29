#!/usr/bin/env bash
# Laboratory 7.2: writes the file nexus.env with new passwords, for you only.
# Usage: ./start.sh
set -euo pipefail
[ -e nexus.env ] && { echo "nexus.env already exists. Move it away first."; exit 1; }
new() { head -c 512 /dev/urandom | tr -dc 'A-Za-z0-9' | cut -c1-24; }
umask 077
cat > nexus.env <<T
export NEXUS_URL=http://127.0.0.1:8081
export ADMIN_PASSWORD=$(new)
export PUBLISHER_PASSWORD=$(new)
export READER_PASSWORD=$(new)
T
echo "nexus.env was written. Only you can read it. Never commit it."
