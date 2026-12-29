#!/usr/bin/env bash
# Laboratory 9.1: writes the CI platform and the project into your work folder.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e ci ] && { echo "ci already exists. Move it away first."; exit 1; }
host_key=/etc/ssh/ssh_host_ed25519_key.pub
[ -r $host_key ] || { echo "The SSH server is missing: sudo apt install openssh-server"; exit 1; }
java_version=$(java -XshowSettings:properties -version 2>&1 |
  sed -n 's/.*java.specification.version = //p')
[ "${java_version%%.*}" -ge 21 ] 2>/dev/null || {
  echo "The Jenkins agent needs Java 21 or newer. Found: ${java_version:-none}."
  echo "Install it: sudo apt install default-jdk"
  echo "If an older Java stays in use, choose: sudo update-alternatives --config java"
  exit 1; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)

# 1. The platform: Jenkins and Gitea, each password made on this machine
cp -r "$here/platform" ci
mkdir ci/secrets && chmod 700 ci/secrets
for name in admin robot; do
  od -An -N12 -tx1 /dev/urandom | tr -d ' \n' > ci/secrets/${name}_password; done
ssh-keygen -q -t ed25519 -N '' -C jenkins-agent -f ci/secrets/agent_key
cut -d' ' -f1,2 $host_key | tr -d '\n' > ci/secrets/host_key
# The folder is closed to others. The files must be readable inside the containers.
chmod 644 ci/secrets/*

# 2. The project: Fees Desk as you finished it in Laboratory 8.2, with tests
mkdir ci/fees-desk
cp -r "$here/../fees-desk/." "$here/../lab08-2/solution/." ci/fees-desk/
cp -r "$here/app/." ci/fees-desk/
cd ci/fees-desk
git init -q -b main
git add -A
git -c user.name="$user" -c user.email="$user@example.com" \
  commit -q -m "Fees Desk 1.1.0 with tests"
printf 'Ready in the folder ci. Your school code is SCH-%04d.\n' $((number % 10000))
