#!/usr/bin/env bash
# Laboratory 4.1: creates a folder with settings for your health monitor.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-monitor}
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
mkdir -p "$dir"
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
cat > "$dir/monitor.conf" <<C
# Settings for monitor.sh. All limits are percentages.
SERVER_NAME=SRV-$(printf '%04d' $((number % 10000)))
DISK_LIMIT=80
MEMORY_LIMIT=90
LOAD_LIMIT=200
SERVICES=systemd-journald noticeboard
LOG_FILE=$(cd "$dir" && pwd)/monitor.log
C
echo "The settings are in $dir/monitor.conf."
