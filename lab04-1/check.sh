#!/usr/bin/env bash
# Laboratory 4.1: runs YOUR monitor.sh with settings that you have not seen.
# Your own settings and log are not touched.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-monitor}
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SRV-%04d' $((number % 10000)))
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; score=0; out=""; status=-1

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
run() {  # run <disk> <memory> <load> <services> [option]: uses test settings
  rm -f "$t/log"
  printf '%s\n' "# test" "SERVER_NAME=$code" "DISK_LIMIT=$1" "MEMORY_LIMIT=$2" \
    "LOAD_LIMIT=$3" "SERVICES=$4" "LOG_FILE=$t/log" > "$t/conf"
  # shellcheck disable=SC2086
  out=$(timeout 30 ./monitor.sh ${5:-} "$t/conf" </dev/null 2>"$t/err"); status=$?; }
good=systemd-journald

healthy() {
  local real told
  run 101 101 1000000 "$good"; [ "$status" = 0 ] || return 1
  [[ $out != *ALERT* && $out == *"$good"* ]] || return 1
  told=$(grep -i disk <<<"$out" | grep -oE '[0-9]+%' | head -n 1 | tr -d %)
  real=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
  [ -n "$told" ] && ((told >= real - 2 && told <= real + 2)); }
disk()    { run 0 101 1000000 "$good"
  [ "$status" = 1 ] && grep -i disk <<<"$out" | grep -q ALERT &&
  [ "$(grep -c ALERT <<<"$out")" = 1 ]; }
memory()  { run 101 0 1000000 "$good"; [ "$status" = 1 ] &&
  grep -i memory <<<"$out" | grep -q ALERT; }
service() { run 101 101 1000000 "no-such-service $good"; [ "$status" = 1 ] &&
  grep no-such-service <<<"$out" | grep -q ALERT &&
  grep "$good" <<<"$out" | grep -q OK; }
mistakes() {
  ./monitor.sh "$t/missing" >/dev/null 2>&1 </dev/null; [ $? = 2 ] || return 1
  run ninety 101 1000000 "$good"; [ "$status" = 2 ] && [ -s "$t/err" ]; }
not_run() {
  [ "$works" = yes ] || return 1
  run 101 101 1000000 "\$(touch $t/hacked) \`touch $t/hacked\`"
  printf 'touch %s/hacked\n' "$t" >> "$t/conf"
  ./monitor.sh "$t/conf" >/dev/null 2>&1 </dev/null; [ ! -e "$t/hacked" ]; }
logged()  {
  run 101 101 1000000 "$good"; ./monitor.sh "$t/conf" >/dev/null 2>&1 </dev/null
  [ -f "$t/log" ] && [ "$(wc -l < "$t/log")" = 2 ] && grep -q "$code" "$t/log"; }
planned() {
  grep -q "^SERVER_NAME=$code\r*$" monitor.conf 2>/dev/null || return 1
  if systemctl is-enabled --quiet monitor.timer 2>/dev/null; then
    systemctl is-active --quiet monitor.timer
  else crontab -l 2>/dev/null | grep -v '^ *#' | grep -q 'monitor\.sh'; fi; }

works=no; if [ -x monitor.sh ] && healthy; then works=yes; fi
check 1 "a healthy machine: all OK, exit status 0"        [ "$works" = yes ]
check 2 "a full disk: ALERT, exit status 1"               disk
check 1 "memory above the limit: ALERT"                   memory
check 1 "a stopped service: ALERT, and the rest checked"  service
check 2 "missing or wrong settings: exit status 2"        mistakes
check 1 "settings are read, and never run"                not_run
check 1 "each run adds one line to the log"               logged
check 1 "it runs on a schedule, with your own settings"   planned

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
