#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones,
# and that the model script survives releases that crash or never answer.
# Needs Docker. IMAGES chooses the Ubuntu versions.
set -uo pipefail
. "$(dirname "$0")/../author/machine.sh"
expect() {  # expect <score> <case>
  local out; out=$(as "/labs/lab04-2/check.sh ada-dev" 2>&1)
  say "$1" "$(score "$out")" "$2" "$out"; }
model='cp /labs/lab04-2/solution/deploy.sh deploy/deploy.sh'
version() { as 'curl -fsS localhost:8090/health' 2>/dev/null |
  sed 's/.*"version": "\([^"]*\)".*/\1/'; }
deploy() { as "cd deploy && ./deploy.sh $1" >/dev/null 2>&1; echo "exit $?, $(version) live"; }

for image in ${IMAGES:-ubuntu:24.04 ubuntu:26.04}; do
  echo "-- $image"; machine "$image"
  expect "" "Laboratory 2.2 not done"
  as '/labs/lab02-2/start.sh ada-dev; /labs/lab02-2/solution/install.sh; cp noticeboard/notices/* /srv/noticeboard/' >/dev/null 2>&1
  as '/labs/lab04-2/start.sh' >/dev/null
  expect 0 "nothing done"
  as "/labs/lab04-2/solution/prepare.sh; $model" >/dev/null 2>&1
  expect 10 "correct answer"
  say "1.0" "$(version)" "release after the checker"

  # Weaker scripts that a learner might write
  as "$model; sed -i 's/ && healthy \"\$version\"//' deploy/deploy.sh"
  expect 6 "script never checks health"
  as "$model; sed -i 's/remote \"curl .*null)/remote \"systemctl is-active noticeboard\")/; s/== .* \]\] \&\&/== active ]] \&\&/' deploy/deploy.sh"
  expect 6 "script checks only that the process runs"
  as "$model; sed -i 's/^if activate \"\$previous\".*/if true; then/' deploy/deploy.sh"
  expect 8 "script reports the fault but does not go back"
  as "$model; sed -i 's/^  fail \"release .version was.*/  exit 0/' deploy/deploy.sh"
  expect 8 "script goes back but reports success"
  as 'cat > deploy/deploy.sh' >/dev/null </dev/null
  docker exec -i "$vm" tee /home/ada/deploy/deploy.sh >/dev/null <<'S'
#!/usr/bin/env bash
s=noticeboard-server; b=/opt/noticeboard
ssh $s mkdir -p $b/releases/$1
scp -q releases/$1/app.py $s:$b/releases/$1/
ssh $s "ln -sfn releases/$1 $b/current; sudo systemctl restart noticeboard.service"
S
  expect 5 "simple script with no checks at all"
  as "$model"; as 'cd deploy && ./deploy.sh 1.1' >/dev/null 2>&1
  root 'echo "deployer ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/deployer'
  expect 9 "deployer may do anything as root"
  root 'install -m 440 /labs/lab04-2/solution/deployer.sudo /etc/sudoers.d/deployer'
  expect 10 "everything repaired"

  # Failures that the model script must survive
  say "exit 0, 1.1 live" "$(deploy 1.1)" "the current release again"
  say "exit 1, 1.1 live" "$(deploy 1.2)" "a release that answers with an error"
  as 'mkdir -p deploy/releases/2.0; echo "raise SystemExit(1)" > deploy/releases/2.0/app.py'
  say "exit 1, 1.1 live" "$(deploy 2.0)" "a release that crashes at once"
  as 'mkdir -p deploy/releases/2.1; echo "import time; time.sleep(9999)" > deploy/releases/2.1/app.py'
  say "exit 1, 1.1 live" "$(deploy 2.1)" "a release that never answers"
  root 'rm /etc/sudoers.d/deployer'
  say "exit 1, 1.1 live" "$(deploy 1.0)" "the restart is not allowed"
  root 'install -m 440 /labs/lab04-2/solution/deployer.sudo /etc/sudoers.d/deployer; mv /home/deployer/.ssh /home/deployer/off'
  say "exit 1, 1.1 live" "$(deploy 1.0)" "the server refuses the key"
  root 'mv /home/deployer/off /home/deployer/.ssh'
  say "exit 0, 1.0 live" "$(deploy 1.0)" "back to an older release on purpose"
done
docker rm -f "$vm" >/dev/null
exit "$bad"
