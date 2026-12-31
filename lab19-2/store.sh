#!/usr/bin/env bash
# Laboratory 19.2: the place for the backups. It stands outside the cluster, like the
# Git server. Run it in the folder gitops.
# Usage: ./store.sh up | key | list | clean | down
#   up     starts the store, and makes its two passwords, once
#   key    gives the cluster what it needs to send backups (a Secret, not in Git)
#   list   shows all backups          clean   keeps the newest 24, and checks the rest
#   down   removes the store WITH ALL BACKUPS
set -euo pipefail
keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
restic() {  # with the hands of the owner: directly in the store, not over the network
  docker run --rm --volumes-from backup-store --user 0 --env RESTIC_CACHE_DIR=/tmp/cache \
    --env RESTIC_PASSWORD="$(cat "$keys/backup_password")" \
    restic/restic:0.20.0 --repo /data/fees "$@"; }
[ -d "$keys" ] || { echo "First run platform.sh."; exit 1; }
case ${1:-} in
  up)
    for name in backup_password store_password; do
      [ -e "$keys/$name" ] || (umask 077; openssl rand -hex 16 | tr -d '\n' > "$keys/$name"); done
    if ! docker start backup-store >/dev/null 2>&1; then
      # append-only: whoever comes over the network can add, but not delete
      docker run -d --name backup-store --network kind --network-alias backup.local \
        --volume backup-data:/data --env OPTIONS="--append-only --private-repos" \
        restic/rest-server:0.15.0 >/dev/null
      docker exec backup-store create_user fees "$(cat "$keys/store_password")" >/dev/null 2>&1
      docker restart backup-store >/dev/null
      restic cat config >/dev/null 2>&1 || restic init >/dev/null
      docker exec --user 0 backup-store chmod -R u+rwX /data; fi
    echo "The store is there: backup.local:8000, append-only" ;;
  key)
    kubectl --context kind-devops -n fees create secret generic backup --dry-run=client -o yaml \
      --from-literal=RESTIC_REPOSITORY="rest:http://fees:$(cat "$keys/store_password")@backup.local:8000/fees" \
      --from-file=RESTIC_PASSWORD="$keys/backup_password" | kubectl --context kind-devops apply -f - ;;
  list) restic snapshots ;;
  clean) restic forget --keep-last 24 --prune --quiet; restic check ;;
  down) docker rm -f backup-store >/dev/null; docker volume rm backup-data >/dev/null
    echo "The store and all backups are gone." ;;
  *) echo "Usage: ./store.sh up | key | list | clean | down"; exit 1 ;;
esac
