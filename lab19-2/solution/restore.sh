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
restic dump "$snapshot" fees.dump |
  k exec -i db-0 -- pg_restore -U fees -d fees --clean --if-exists --no-owner \
    --single-transaction
k exec db-0 -- psql -U fees -d fees -Atc "SELECT count(*) || ' payments are back' FROM payments"
