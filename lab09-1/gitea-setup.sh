#!/usr/bin/env bash
# Laboratory 9.1: creates your Gitea account, the robot's account and the
# repository. You may run it again. Run it inside the folder ci.
# Usage: ../../lab09-1/gitea-setup.sh <username>
set -euo pipefail
user=${1:?Usage: gitea-setup.sh <username>}
api=http://gitea:3000/api/v1
password=$(cat secrets/admin_password)
ask() { curl --noproxy gitea -sS -o /dev/null -w '%{http_code}' -u "$user:$password" \
  -H 'Content-Type: application/json' "$@"; }

account() {  # account <name> <password> [--admin]
  local name=$1 word=$2; shift 2
  if docker compose exec -T gitea gitea admin user list | awk '{print $2}' |
     grep -qxF "$name"; then echo "exists:  account $name"; return; fi
  docker compose exec -T gitea gitea admin user create --username "$name" \
    --password "$word" --email "$name@example.com" \
    --must-change-password=false "$@" >/dev/null
  echo "created: account $name"
}
result() {  # result <HTTP status> <what>
  case $1 in
    201) echo "created: $2" ;;
    204) echo "set:     $2" ;;
    409)     echo "exists:  $2" ;;
    *)       echo "FAILED with HTTP $1: $2" >&2; exit 1 ;;
  esac
}
for _ in {1..60}; do  # wait until Gitea is ready
  curl --noproxy gitea -fs -o /dev/null http://gitea:3000/api/healthz && break; sleep 2; done
account "$user" "$password" --admin
account robot "$(cat secrets/robot_password)"
result "$(ask -d '{"name": "fees-desk", "private": true, "default_branch": "main"}' \
  $api/user/repos)" "repository fees-desk"
result "$(ask -X PUT -d '{"permission": "read"}' \
  "$api/repos/$user/fees-desk/collaborators/robot")" "right to read for robot"
