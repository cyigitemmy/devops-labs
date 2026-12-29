#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right script and rejects weaker ones,
# and that the model script survives difficult situations. Needs Docker.
set -uo pipefail
. "$(dirname "$0")/../author/machine.sh"
expect() {  # expect <score> <case> [username]
  local out; out=$(as "/labs/lab04-1/check.sh ${3:-ada-dev}")
  say "$1" "$(score "$out")" "$2" "$out"; }
model='cp /labs/lab04-1/solution/monitor.sh monitor/monitor.sh'
change() { as "$model; sed -i '$1' monitor/monitor.sh"; }

for image in ${IMAGES:-ubuntu:24.04 ubuntu:26.04}; do
  echo "-- $image"; machine "$image"
  as '/labs/lab04-1/start.sh ada-dev' >/dev/null
  expect 0 "nothing done"
  as "$model"; expect 9 "no schedule yet"
  root 'cd /labs/lab04-1/solution; for f in monitor.service monitor.timer; do
        sed "s/USERNAME/ada/g; s#devops-labs/work/##g" $f > /etc/systemd/system/$f; done
        systemctl daemon-reload; systemctl -q enable --now monitor.timer' 2>/dev/null
  expect 10 "correct answer"
  expect 9 "another learner's work" someone-else

  # Weaker scripts that a learner might write
  change '$ d'; expect 6 "always reports success"
  change 's/-ge "\$3"/-ge 80/'; expect 7 "limits fixed inside the script"
  change 's/-ge "\$3"/> "$3"/'; as 'cat monitor/monitor.sh' | grep -q '> "$3"' && expect 6 "text sign used to compare numbers"
  change 's/^  \[\[ \${set\[\$key\]:-} =~ .*/  :/'; expect 8 "settings are not checked"
  change 's/^done < "\$1"/done < "$1"; . "$1" 2>\/dev\/null/'; expect 9 "settings are run as a script"
  change 's/^  else say ALERT "service.*/  else say ALERT "service $service is not running"; break; fi/'
  expect 9 "stops at the first stopped service"
  as 'printf "#!/bin/bash\necho OK disk 5%%\n" > monitor/monitor.sh'
  expect 1 "a script that only pretends"

  # What the model script must survive
  as "$model"
  say 'exit 2' "$(as 'cd monitor; ./monitor.sh; echo "exit $?"' 2>/dev/null)" "no settings file given"
  say 'exit 2' "$(as 'cd monitor; ./monitor.sh -x monitor.conf; echo "exit $?"' 2>/dev/null)" "an unknown option"
  as 'cd monitor; sed "s#^LOG_FILE=.*#LOG_FILE=/proc/no/log#; s/ noticeboard//" monitor.conf > c2'
  say 'exit 2' "$(as 'cd monitor; ./monitor.sh -q c2 >/dev/null; echo "exit $?"' 2>/dev/null)" "a log that cannot be written"
  say 'ALERT service noticeboard is not running' "$(as 'cd monitor; ./monitor.sh -q monitor.conf')" "quiet mode prints only problems"
  say '0' "$(as 'cd monitor; ls /tmp/tmp.* 2>/dev/null | wc -l')" "temporary files left behind"
  root 'systemctl start monitor.service' 2>/dev/null
  say 'failed' "$(root 'systemctl is-failed monitor.service')" "systemd marks a run with problems as"
done
docker rm -f "$vm" >/dev/null
exit "$bad"
