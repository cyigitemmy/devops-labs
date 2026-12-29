#!/usr/bin/env bash
# Laboratory 2.2: checks the Noticeboard service, its account and its files.
# It changes nothing and does not need sudo.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
service=noticeboard; score=0

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
property() { systemctl show -p "$1" --value "$service" 2>/dev/null; }
in_group() { [[ " $(id -nG "$1" 2>/dev/null) " == *" $2 "* ]]; }

safe_account() {
  local entry id shell
  entry=$(getent passwd noticeboard) || return 1
  IFS=: read -r _ _ id _ _ _ shell <<<"$entry"
  [ "$id" -gt 0 ] && [ "$id" -lt 1000 ] &&
  [[ $shell == */nologin || $shell == */false ]] &&
  ! in_group noticeboard sudo && ! in_group noticeboard root; }
runs_as_account() {
  local pid; pid=$(property MainPID)
  [ "$(property ActiveState)" = active ] && [ "${pid:-0}" -gt 0 ] &&
  [ "$(ps -o user:32= -p "$pid" | tr -d ' ')" = noticeboard ]; }
at_boot()        { [ "$(systemctl is-enabled "$service" 2>/dev/null)" = enabled ]; }
after_crash()    { [[ $(property Restart) =~ ^(on-failure|on-abnormal|always)$ ]]; }
shows_code()     {
  local page; page=$(curl -fsS -m 5 http://127.0.0.1:8090/ 2>/dev/null) &&
  [[ $page == *"($code)"* ]]; }
can_write() {  # can_write <account> <path>: from the owner, group and mode
  local owner group mode; read -r owner group mode < <(stat -c '%U %G %a' "$2")
  mode=$((8#$mode))
  if [ "$owner" = "$1" ]; then ((mode & 0200))
  elif in_group "$1" "$group"; then ((mode & 0020))
  else ((mode & 0002)); fi; }
program_safe() {
  local path=/opt/noticeboard/current/app.py
  path=$(readlink -e "$path") || return 1
  runs_as_account || return 1
  while [ "$path" != / ]; do
    if can_write noticeboard "$path"; then return 1; fi
    path=$(dirname "$path")
  done; }
secret_safe() {
  [ "$(stat -c '%U %a' /etc/noticeboard/staff-token 2>/dev/null)" = "root 600" ] ||
  [ "$(stat -c '%U %a' /etc/noticeboard/staff-token 2>/dev/null)" = "root 400" ]; }
folder_shared() {
  local mode; mode=$((8#$(stat -c '%a' /srv/noticeboard 2>/dev/null || echo 0)))
  [ "$(stat -c '%G' /srv/noticeboard 2>/dev/null)" = editors ] &&
  (((mode & 02020) == 02020)) && (((mode & 0002) == 0)) &&
  ! can_write noticeboard /srv/noticeboard && in_group "$(id -un)" editors; }

check 1 "noticeboard is a system account that nobody can log in to" safe_account
check 2 "the service is running as that account"          runs_as_account
check 1 "it starts when the machine starts"               at_boot
check 1 "it restarts after a crash"                       after_crash
check 1 "the page shows your own code, $code"          shows_code
check 2 "the service cannot change its own program"       program_safe
check 1 "only root can read the staff token file"         secret_safe
check 1 "editors, including you, can add notices"         folder_shared

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
