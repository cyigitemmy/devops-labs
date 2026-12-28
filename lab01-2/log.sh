#!/usr/bin/env bash
# Laboratory 1.2: prints four weeks of deployments. The same username always
# gives the same log; different usernames give different logs.
# Usage: ./log.sh <username>
set -euo pipefail
user=${1:?Usage: ./log.sh <username>}
seed=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
rnd() { seed=$(( (seed * 1103515245 + 12345) % 2147483648 ))
        R=$(( (seed >> 8) % $1 )); }
export TZ=UTC

rnd 3; count=$((8 + 4 * R))          # 8, 12 or 16 deployments
rnd 3; failures=$((2 + R))           # 2, 3 or 4 of them fail
rnd 3; fixes=$((1 + R))              # 1, 2 or 3 are unplanned fixes
declare -A failed=() fix=()
while [ "${#failed[@]}" -lt "$failures" ]; do rnd "$count"; failed[$R]=1; done
while [ "${#fix[@]}" -lt "$fixes" ]; do rnd $((count - 1)); fix[$((R + 1))]=1; done

echo "id,committed,deployed,reason,failed,restored"
start=1803891600                     # Monday 1 March 2027, 09:00
for ((i = 0; i < count; i++)); do
  rnd 8; at=$((start + (i * 28 / count) * 86400 + R * 3600))
  rnd 90; from=$((at - (4 + R) * 3600))
  reason=planned; [ -n "${fix[$i]:-}" ] && reason=fix
  if [ -n "${failed[$i]:-}" ]; then
    rnd 30; printf -v back '%(%F %H:%M)T' $((at + (20 + 10 * R) * 60)); state=yes
  else state=no; back=; fi
  printf '%d,%(%F %H:%M)T,%(%F %H:%M)T,%s,%s,%s\n' \
    $((i + 1)) "$from" "$at" "$reason" "$state" "$back"
done
