#!/usr/bin/env bash
# Removes production: both colours, the balancer, the database with its data,
# and the folder /srv/fees-desk. It asks first. Jenkins and Gitea stay.
set -euo pipefail
read -r -p "This deletes production with all payments. Type yes to go on: " answer
[ "$answer" = yes ] || { echo "Nothing was deleted."; exit 1; }
for project in fees-blue fees-green fees-prod; do
  docker compose -p $project down -v 2>/dev/null || true; done
sudo rm -rf /srv/fees-desk
echo "Production is gone."
