#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones,
# and that the service survives a crash and a restart of the machine.
# Needs Docker. IMAGES chooses the Ubuntu versions.
set -uo pipefail
. "$(dirname "$0")/../author/machine.sh"
expect() {  # expect <score> <case> [username]
  local out; out=$(as "/labs/lab02-2/check.sh ${3:-ada-dev}")
  say "$1" "$(score "$out")" "$2" "$out"; }
unit=/etc/systemd/system/noticeboard.service
page() { for _ in {1..15}; do as 'curl -fsS localhost:8090/health' 2>/dev/null |
  grep -o '"status": "ok"' && return; sleep 1; done; }

for image in ${IMAGES:-ubuntu:24.04 ubuntu:26.04}; do
  echo "-- $image"; machine "$image"
  expect 0 "nothing done"
  as '/labs/lab02-2/start.sh ada-dev; /labs/lab02-2/solution/install.sh' >/dev/null 2>&1
  page >/dev/null
  expect 10 "correct answer"
  expect 9 "another learner's work" someone-else

  root "sed -i 's/^User=/#User=/' $unit; systemctl daemon-reload; systemctl restart noticeboard"
  expect 6 "service runs as root"
  root "sed -i 's/^#User=/User=/; s/^Restart=.*/Restart=no/' $unit; systemctl daemon-reload; systemctl restart noticeboard"
  expect 9 "no restart after a crash"
  root "sed -i 's/^Restart=.*/Restart=on-failure/' $unit; systemctl daemon-reload; systemctl -q disable noticeboard" 2>/dev/null
  expect 9 "not started with the machine"
  root 'systemctl -q enable noticeboard; chown noticeboard /opt/noticeboard/releases/1.0/app.py' 2>/dev/null
  expect 8 "service owns its own program"
  root 'chown root /opt/noticeboard/releases/1.0/app.py; chmod 777 /opt/noticeboard/releases'
  expect 8 "anyone can replace the program"
  root 'chmod 755 /opt/noticeboard/releases; chmod 644 /etc/noticeboard/staff-token'
  expect 9 "everyone can read the token"
  root 'chmod 600 /etc/noticeboard/staff-token; chmod 2777 /srv/noticeboard'
  expect 9 "everyone can write notices"
  root 'chmod 2775 /srv/noticeboard; usermod -s /bin/bash noticeboard'
  expect 9 "service account can log in"
  root 'usermod -s /usr/sbin/nologin noticeboard'
  expect 10 "everything repaired"

  want='"status": "ok"'
  as 'cp noticeboard/notices/*.txt /srv/noticeboard/'
  say '-rw-rw-r-- editors' "$(root "stat -c '%A %G' /srv/noticeboard/1-welcome.txt")" "a new notice belongs to the editors"
  say 'no' "$(root 'runuser -u noticeboard -- touch /srv/noticeboard/x 2>/dev/null && echo yes || echo no')" "the service can write a notice"
  say '401' "$(as 'curl -s -o /dev/null -w "%{http_code}" localhost:8090/visits')" "visits without the token"
  as 'curl -s localhost:8090/ >/dev/null'
  say '{"visits": 1}' "$(as 'curl -s -H "Authorization: Bearer $(cat noticeboard/staff-token)" localhost:8090/visits' | sed 's/[0-9]\+/1/')" "visits with the token"
  root 'systemctl kill --signal=SIGKILL noticeboard'; sleep 1
  say "$want" "$(page)" "service after its process was killed"
  docker restart -t 20 "$vm" >/dev/null; ready
  say "$want" "$(page)" "service after the machine restarted"
done
docker rm -f "$vm" >/dev/null
exit "$bad"
