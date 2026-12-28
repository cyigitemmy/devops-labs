#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
# Needs Docker. Each case is a fresh Ubuntu container prepared in a different way.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); image=${IMAGE:-ubuntu:24.04}; bad=0
good='apt-get update -q; apt-get install -y -q git curl nano python3 openssh-server ca-certificates; mkdir -p /run/sshd; useradd -m ada'
docker build -q -t lab01-1-test ${DOCKER_BUILD_ARGS:-} - >/dev/null <<D || exit 1
FROM $image
RUN ($good) >/dev/null 2>&1
D
id='git config --global user.name ada-dev; git config --global user.email ada@example.com; git config --global init.defaultBranch main;'
expect() {  # expect <score> <case> <root commands> <user commands> [login]
  out=$(docker run --rm ${DOCKER_RUN_ARGS:-} -v "$here/check.sh:/check.sh:ro" lab01-1-test bash -c \
    "$3 su ${5:-ada} -m -c 'export HOME=/tmp/h; mkdir -p /tmp/h; $4 /check.sh ada-dev'")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"; else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi
}
sshd='/usr/sbin/sshd;'
expect 10 "correct answer" "$sshd" "$id"
expect 9 "working as root" "$sshd" "$id" root
expect 9 "SSH server not running" "" "$id"
expect 9 "Git identity not set" "$sshd" ""
expect 8 "nano not installed" "$sshd rm /usr/bin/nano;" "$id"
expect 8 "Ubuntu too old" "$sshd sed -i 's/^VERSION_ID=.*/VERSION_ID=22.04/' /etc/os-release;" "$id"
docker rmi -f lab01-1-test >/dev/null
exit $bad
