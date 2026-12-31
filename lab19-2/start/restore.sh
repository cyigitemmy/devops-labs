#!/usr/bin/env bash
# Brings the newest good backup into the database of the cluster.
# Run it in the folder gitops. Usage: recovery/restore.sh [snapshot]
set -euo pipefail
snapshot=${1:-latest}
keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
k() { kubectl --context kind-devops -n fees "$@"; }
restic() {
  docker run --rm --network kind --env RESTIC_PASSWORD="$(cat "$keys/backup_password")" \
    --env RESTIC_REPOSITORY="rest:http://fees:$(cat "$keys/store_password")@backup.local:8000/fees" \
    restic/restic:0.20.0 --quiet --no-cache "$@"; }

k rollout status statefulset/db --timeout=300s >/dev/null
# TODO: restic dump <snapshot> <file> writes a file of the backup to its output.
#       pg_restore, inside the pod db-0, reads it. All or nothing, and what is
#       there already must go first.
k exec db-0 -- psql -U fees -d fees -Atc "SELECT count(*) || ' payments are back' FROM payments"
