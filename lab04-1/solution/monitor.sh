#!/usr/bin/env bash
# Checks the disk, the memory, the load and the services of this machine.
# Usage: ./monitor.sh [-q] <settings file>      -q: print only problems
# Exit status: 0 all well, 1 problems found, 2 the monitor itself could not work
set -uo pipefail

quiet=no
problems=0
report=$(mktemp) || exit 2
trap 'rm -f "$report"' EXIT

fail() { echo "ERROR: $*" >&2; exit 2; }

say() {  # say <OK or ALERT> <message>
  if [ "$1" = ALERT ]; then problems=$((problems + 1)); fi
  if [ "$1" = ALERT ] || [ "$quiet" = no ]; then
    printf '%-5s %s\n' "$1" "$2" >> "$report"
  fi
}

compare() {  # compare <name> <value> <limit>
  [[ $2 =~ ^[0-9]+$ ]] || fail "cannot measure $1"
  if [ "$2" -ge "$3" ]; then say ALERT "$1 $2% (limit $3%)"
  else say OK "$1 $2%"; fi
}

# 1. Read the command line
while getopts q option; do
  case $option in
    q) quiet=yes ;;
    *) fail "usage: ./monitor.sh [-q] <settings file>" ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || fail "usage: ./monitor.sh [-q] <settings file>"
[ -r "$1" ] || fail "cannot read $1"

# 2. Read the settings as text. They are never run as commands.
declare -A set=()
while IFS='=' read -r key value; do
  case $key in
    '' | '#'*) continue ;;
    SERVER_NAME | DISK_LIMIT | MEMORY_LIMIT | LOAD_LIMIT | SERVICES | LOG_FILE)
      set[$key]=$value ;;
    *) fail "unknown setting: $key" ;;
  esac
done < "$1"
for key in DISK_LIMIT MEMORY_LIMIT LOAD_LIMIT; do
  [[ ${set[$key]:-} =~ ^[0-9]+$ ]] || fail "$key must be a whole number"
done
[ -n "${set[LOG_FILE]:-}" ] || fail "LOG_FILE is missing"

# 3. Measure
disk=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
memory=$(free | awk '/^Mem:/ {printf "%d", ($2 - $7) * 100 / $2}')
load=$(awk -v n="$(nproc)" '{printf "%d", $1 * 100 / n}' /proc/loadavg)
compare "disk /" "$disk" "${set[DISK_LIMIT]}"
compare "memory" "$memory" "${set[MEMORY_LIMIT]}"
compare "load" "$load" "${set[LOAD_LIMIT]}"
read -ra services <<< "${set[SERVICES]:-}"
for service in "${services[@]}"; do
  if systemctl is-active --quiet "$service"; then say OK "service $service"
  else say ALERT "service $service is not running"; fi
done

# 4. Report: to the screen, and one line to the log
cat "$report"
if [ "$problems" -eq 0 ]; then result=OK; else result=ALERT; fi
echo "$(date '+%F %T') ${set[SERVER_NAME]:-?} $result problems=$problems" \
  >> "${set[LOG_FILE]}" || fail "cannot write to ${set[LOG_FILE]}"
[ "$problems" -eq 0 ]
