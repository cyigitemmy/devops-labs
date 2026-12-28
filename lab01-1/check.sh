#!/usr/bin/env bash
# Laboratory 1.1: checks that the lab machine is ready. It changes nothing.
# Usage: ./check.sh <username>
set -uo pipefail
user=${1:?Usage: ./check.sh <username>}
score=0

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
version() { ( . /etc/os-release && [ "$ID" = ubuntu ] &&
              [ "${VERSION_ID%%.*}" -ge 24 ] ); }
memory()  { [ "$(awk '/^MemTotal/ {print $2}' /proc/meminfo)" -ge 3500000 ]; }
disk()    { [ "$(df -Pk "$HOME" | awk 'NR==2 {print $4}')" -ge 10000000 ]; }
tools()   { local t; for t in git curl nano python3 ssh; do
              command -v "$t" >/dev/null || return 1; done; }
ordinary(){ [ "$(id -u)" -ne 0 ]; }
ssh_up()  { local line; exec 3<>/dev/tcp/127.0.0.1/22 || return 1
            read -r -t 5 line <&3; exec 3>&-; [[ $line == SSH-2.0-* ]]; } 2>/dev/null
identity(){ [ "$(git config --global user.name)" = "$user" ] &&
            [[ $(git config --global user.email) == *@*.* ]] &&
            [ "$(git config --global init.defaultBranch)" = main ]; } 2>/dev/null
internet(){ curl -s -m 15 -o /dev/null https://github.com; }

check 2 "Ubuntu 24.04 or newer is running"            version
check 1 "the machine has about 4 GB of memory or more" memory
check 1 "at least 10 GB of disk space is free"        disk
check 2 "git, curl, nano, python3 and ssh are installed" tools
check 1 "you are working as an ordinary user"         ordinary
check 1 "the SSH server answers on port 22"           ssh_up
check 1 "Git knows your name, email and main branch"  identity
check 1 "the Internet can be reached"                 internet

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
