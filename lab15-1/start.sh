#!/usr/bin/env bash
# Laboratory 15.1: writes your starting files into the folder servers.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e servers ] && { echo "The folder servers already exists. Move it away first."; exit 1; }
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
cp -r "$here/start" servers
mkdir servers/{files,group_vars,templates}
cat > servers/group_vars/web.yaml <<T
# Values for all servers of the group "web"
school_code: $code
noticeboard_version: "1.0"
noticeboard_port: 8090
# This password stands here for everybody to read. Laboratory 15.2 repairs it.
staff_token: $(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
T
echo "Ready in the folder servers. Your school code is $code."
