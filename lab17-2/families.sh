#!/usr/bin/env bash
# Plays the families: every two seconds, one opens the page, and one pays.
# Prints a line every ten seconds. Usage: families.sh [seconds]
set -uo pipefail
page=${PAGE:-http://127.0.0.1:8000}; end=$((SECONDS + ${1:-86400}))
names=("Amina Bello" "Chidi Okeke" "Zainab Musa" "Tunde Ade" "Efua Mensah")
status() { curl --noproxy '*' -s -o /dev/null -m 5 -w '%{http_code}' "$@"; }
n=0; opened=0; paid=0; failed=0
while [ $SECONDS -lt $end ]; do
  if [ "$(status "$page/")" = 200 ]; then opened=$((opened + 1)); else failed=$((failed + 1)); fi
  code=$(status -d "student=${names[n % 5]}&amount=$((20 + n % 30))000" "$page/payments")
  case $code in 2??|3??) paid=$((paid + 1)) ;; *) failed=$((failed + 1)) ;; esac
  n=$((n + 1)); [ $((n % 5)) != 0 ] || echo "$(date +%T)  opened: $opened  paid: $paid  failed: $failed"
  sleep 2
done
