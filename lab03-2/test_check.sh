#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right repairs and rejects wrong ones,
# and that stop.sh leaves nothing behind. Needs Docker.
set -uo pipefail
. "$(dirname "$0")/../author/machine.sh"
expect() {  # expect <score> <case> [username]
  local out; out=$(sleep 1; as "/labs/lab03-2/check.sh ${3:-ada-dev}")
  say "$1" "$(score "$out")" "$2" "$out"; }
code() { as "curl -s -m 3 -o /dev/null http://$1/" >/dev/null 2>&1; echo "curl exit status $?"; }
unit() { root "sed -i 's/^$2=.*/$2=$3/' /etc/clinic/$1.env; systemctl restart clinic-$1"; }

for image in ${IMAGES:-ubuntu:24.04 ubuntu:26.04}; do
  echo "-- $image"; machine "$image"
  root 'cp /etc/hosts /root/before; ls /etc/systemd/system > /root/units'
  expect 0 "not installed"
  as '/labs/lab03-2/start.sh ada-dev' >/dev/null
  expect 0 "nothing repaired"
  say "curl exit status 7"  "$(code reception.clinic.test:8101)" "reception is refused"
  say "curl exit status 28" "$(code billing.clinic.test:8104)" "billing times out"
  say "curl exit status 28" "$(code records.clinic.test:8105)" "records times out"
  as '/labs/lab03-2/solution/repair.sh' >/dev/null 2>&1
  expect 10 "correct answer"
  expect 0 "another learner's work" someone-else
  for s in pharmacy billing; do unit "$s" ADDRESS 0.0.0.0; done
  expect 6 "every service opened to the network"
  for s in pharmacy billing; do unit "$s" ADDRESS 127.0.0.1; done
  root 'systemctl -q disable clinic-reception' 2>/dev/null
  expect 9 "started but not enabled"
  root 'systemctl -q enable clinic-reception' 2>/dev/null
  unit pharmacy PORT 8120; expect 8 "pharmacy still on the wrong port"
  unit pharmacy PORT 8102; expect 10 "everything repaired"
  as '/labs/lab03-2/stop.sh' >/dev/null
  say "clean" "$(root 'cmp -s /etc/hosts /root/before && ls /etc/systemd/system | cmp -s - /root/units && [ ! -e /etc/clinic ] && [ ! -e /opt/clinic ] && [ -z "$(nft list tables)" ] && echo clean')" "after stop.sh the machine is"
done
docker rm -f "$vm" >/dev/null
exit "$bad"
