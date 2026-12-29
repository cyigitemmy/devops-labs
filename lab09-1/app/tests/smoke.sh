#!/usr/bin/env bash
# Starts the whole application from the new images, records one payment, and
# waits for its receipt. Everything is removed at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
export DB_PASSWORD=only-for-this-test
dc() { docker compose -p "fees-test-${BUILD_NUMBER:-local}" -f compose.yaml -f tests/no-ports.yaml "$@"; }
trap 'dc down -v >/dev/null 2>&1' EXIT

dc up -d --no-build --wait --wait-timeout 120 || { dc logs --tail 20; exit 1; }
dc exec -T web wget -q -O /dev/null \
  --post-data 'student=Smoke Test&amount=1000' http://127.0.0.1:8080/payments
for _ in {1..20}; do
  if [[ $(dc exec -T web wget -q -O - http://127.0.0.1:8080/) == *RCT-000001* ]]; then
    echo "smoke test passed: the payment received its receipt"; exit 0
  fi
  sleep 1
done
echo "smoke test FAILED: no receipt after 20 seconds"; dc logs --tail 20; exit 1
