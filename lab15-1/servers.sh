#!/usr/bin/env bash
# Starts or removes the practice servers. Each has SSH and its own address.
# Usage: ./servers.sh up <folder of the project> [public key] | down
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
declare -A address=([door]=10.15.0.10 [web1]=10.15.0.11 [web2]=10.15.0.12)
case ${1:-} in
  up)
    folder=${2:?Usage: ./servers.sh up <folder> [public key]}; key=${3:-$HOME/.ssh/id_ed25519.pub}
    [ -f "$key" ] || { echo "There is no key $key. Make one: ssh-keygen -t ed25519"; exit 1; }
    docker build -q -t lab15-server "$here/server" >/dev/null
    docker network inspect school >/dev/null 2>&1 || docker network create --subnet 10.15.0.0/24 school >/dev/null
    : > "$folder/known_hosts"
    for name in door web1 web2; do
      docker rm -f $name >/dev/null 2>&1 || true
      # shellcheck disable=SC2086
      docker run -d --name $name --hostname $name --network school --ip "${address[$name]}" \
        --privileged --cgroupns=private --tmpfs /run --tmpfs /run/lock ${SERVER_OPTIONS:-} lab15-server >/dev/null
      docker exec -i $name bash -c 'ssh-keygen -q -t ed25519 -N "" -f /etc/ssh/ssh_host_ed25519_key
        install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
        umask 077; cat > /home/deploy/.ssh/authorized_keys; chown deploy: /home/deploy/.ssh/authorized_keys' < "$key"
      # The way that nobody can listen to: the key of the server comes from inside.
      echo "${address[$name]} $(docker exec $name cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)" >> "$folder/known_hosts"
      for _ in {1..30}; do docker exec $name systemctl is-active -q ssh.socket && break; sleep 1; done
      echo "$name ${address[$name]}"
    done ;;
  down)
    docker rm -f door web1 web2 >/dev/null 2>&1 || true
    docker network rm school >/dev/null 2>&1 || true; echo "The servers are gone." ;;
  *) echo "Usage: ./servers.sh up <folder> [public key] | down"; exit 1 ;;
esac
