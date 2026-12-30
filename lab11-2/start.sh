#!/usr/bin/env bash
# Laboratory 11.2: prepares the "production server", the folder /srv/fees-desk.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
prod=/srv/fees-desk
[ -e $prod ] && { echo "$prod already exists. Remove it first with cleanup.sh."; exit 1; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
# You and the agent of Jenkins are in the group docker. Nobody else may look in.
sudo install -d -o "$(id -un)" -g docker -m 2770 $prod $prod/balancer
( umask 027
  password=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
  printf 'DB_PASSWORD=%s\nSCHOOL_CODE=%s\n' "$password" "$code" > $prod/.env )
install -m 660 /dev/null $prod/history.txt
install -m 660 /dev/null $prod/lock
echo "Production is prepared in $prod. Nothing is running yet."
