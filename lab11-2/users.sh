#!/usr/bin/env bash
# Plays the families: they open the page, and one in three follows the link with
# the family name from the school's letter. Prints a line every five seconds.
# Usage: users.sh [seconds]            (without a number: until Ctrl+C)
set -uo pipefail
page=${PAGE:-http://127.0.0.1:8090}; end=$((SECONDS + ${1:-86400}))
get() { curl --noproxy '*' -s -o /dev/null -m 5 -w '%{http_code} %header{x-version}' "$@"; }
if ! curl --noproxy '*' -s -m 5 "$page/" | grep -q RCT-; then  # the first payments
  for payment in "Amina Bello:45000" "Zainab:30000" "Musa Ibrahim:52000"; do
    get -d "student=${payment%:*}&amount=${payment#*:}" "$page/payments" >/dev/null; done
fi
sum=0; failed=0
while [ $SECONDS -lt $end ]; do
  declare -A seen=(); wrong=0; stop=$((SECONDS + 5)); n=0
  while [ $SECONDS -lt $stop ]; do
    path=/; [ $((n++ % 3)) = 0 ] && path='/?family=Bello'
    read -r status version < <(get "$page$path"; echo)
    sum=$((sum + 1)); seen[${version:-none}]=$((${seen[${version:-none}]:-0} + 1))
    [ "$status" = 200 ] || { wrong=$((wrong + 1)); failed=$((failed + 1)); }
    sleep 0.05
  done
  line=$(for v in "${!seen[@]}"; do printf '%s: %-4s \n' "$v" "${seen[$v]}"; done | sort | tr -d '\n')
  printf '%s  failed: %-3s  | %s\n' "$(date +%T)" "$wrong" "$line"
done
echo "$sum requests, $failed failed"
