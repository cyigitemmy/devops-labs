#!/usr/bin/env bash
# Laboratory 4.2: runs YOUR deploy.sh with three releases that you have not seen,
# then returns to the release that it found.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-deploy}
here=$(cd "$(dirname "$0")" && pwd)
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
good=$((number % 900 + 100)).1; broken=$((number % 900 + 100)).2
score=0
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
remote()  { ssh -n -o BatchMode=yes -o ConnectTimeout=5 noticeboard-server "$@"; }
running() {  # the version that the service itself reports
  curl -fsS -m 5 http://127.0.0.1:8090/health 2>/dev/null |
    sed -n 's/.*"version": "\([^"]*\)".*/\1/p'; }
live() {  # live <version>: a service may need a moment after a restart
  for _ in {1..5}; do [ "$(running)" = "$1" ] && return 0; sleep 1; done
  return 1; }
deploy()  { timeout 120 ./deploy.sh "$@" </dev/null >/dev/null 2>&1; }
process() { systemctl show -p MainPID --value noticeboard 2>/dev/null; }

key_login()   { [ "$(remote id -un 2>/dev/null)" = deployer ]; }
key_private() {
  local file; file=$(ssh -G noticeboard-server 2>/dev/null |
    sed -n 's/^identityfile //p' | head -1); file=${file/#\~/$HOME}
  [ -f "$file" ] && [ "$(stat -c %a "$file")" = 600 ] && key_login; }
limited()     { key_login && ! remote sudo -n true 2>/dev/null; }

before=$(running)
[ -n "$before" ] ||
  echo "NOTE: Noticeboard is not healthy. Finish Laboratory 2.2 first."
works=no; reported=no; returned=no; refused=no
if [ -x deploy.sh ] && [ -n "$before" ]; then
  echo "Running your deploy.sh. This can take a minute."
  "$here/release.sh" "$good" releases
  "$here/release.sh" "$broken" releases broken
  deploy "$good" && live "$good" && works=yes
  if [ "$works" = yes ]; then
    pid=$(process)
    ! deploy 99999.9 && [ "$(process)" = "$pid" ] && refused=yes
    deploy "$broken" || reported=yes
    live "$good" && returned=yes
  fi
  # Tidy up
  rm -rf "releases/$good" "releases/$broken"
  if [ "$(running)" != "$before" ]; then deploy "$before"; fi
  if live "$before"; then
    remote "rm -rf /opt/noticeboard/releases/$good /opt/noticeboard/releases/$broken"
  else echo "NOTE: release $before is NOT running again. Deploy it yourself."; fi
fi

check 1 "the key opens the deployer account, with no password" key_login
check 1 "only you can read the private key"               key_private
check 1 "deployer cannot act as administrator"            limited
check 2 "your script put a new release live"              [ "$works" = yes ]
check 1 "a missing release is refused, and nothing changes" [ "$refused" = yes ]
check 2 "a broken release is reported as an error"        [ "$reported" = yes ]
check 2 "the previous release is live again after it"     [ "$returned" = yes ]

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
