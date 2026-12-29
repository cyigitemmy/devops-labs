#!/usr/bin/env bash
# Laboratory 7.2: asks your Nexus for the packages, as two different users.
# It changes nothing. Run it in "work", where nexus.env and fee-rules are.
# Usage: ./check.sh <username> [folder of Laboratory 7.1]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-fee-rules}
n=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
version=1.$((1 + n / 70 % 8)).0; score=0
[ -r nexus.env ] || { echo "nexus.env is not in this folder."; exit 2; }
. ./nexus.env
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
here=$(cd "$(dirname "$0")" && pwd)
"$here/../lab07-1/start.sh" "$user" "$t/fresh" > /dev/null
cmp -s "$t/fresh/RULE.md" "$dir/RULE.md" || {
  echo "$dir/RULE.md is missing, or belongs to another username."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
ask() {  # ask <user or -> <curl option...>: prints the HTTP status
  local who=$1; shift
  case $who in
    reader) set -- -u "reader:$READER_PASSWORD" "$@" ;;
    publisher) set -- -u "publisher:$PUBLISHER_PASSWORD" "$@" ;;
  esac
  curl -s -m 30 -o "$t/answer" -w '%{http_code}' "$@"; }
maven=$NEXUS_URL/repository/fees-maven/ng/feesdesk/fee-rules
npm=$NEXUS_URL/repository/fees-npm/@feesdesk/fee-rules
jar=$maven/$version/fee-rules-$version.jar
port=${NEXUS_URL##*:}

[ "$(ask - "$NEXUS_URL/service/rest/v1/status")" = 200 ] || {
  echo "Nexus does not answer at $NEXUS_URL."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }

safe_place() {  # only on this machine, and not as root
  local places; places=$(ss -Hltn "sport = :$port" | awk '{print $4}')
  [ -n "$places" ] && ! grep -qvE '^(\[::ffff:)?127\.0\.0\.1\]?:' <<<"$places" &&
  ! pgrep -u root -f 'java.*nexus' > /dev/null; }
closed()  { [ "$(ask - "$jar")" = 401 ]; }
same_jar() { [ "$(ask reader "$jar")" = 200 ] && [ -s "$t/answer" ] &&
  cmp -s "$t/answer" "$dir/release/fee-rules-$version.jar" &&
  [ "$(ask reader "${jar%.jar}.pom")" = 200 ] && grep -q "<version>$version</version>" "$t/answer"; }
same_tgz() {
  [ "$(ask reader "$npm/-/fee-rules-$version.tgz")" = 200 ] || return 1
  mkdir -p "$t/a" "$t/b"
  tar xzf "$t/answer" -C "$t/a" &&
  tar xzf "$dir/release/feesdesk-fee-rules-$version.tgz" -C "$t/b" &&
  [ -f "$t/a/package/cli.js" ] && diff -r "$t/a" "$t/b" > /dev/null; } 2>/dev/null
# These attempts must be refused. They are made only if exactly the same file is
# there already, so that nothing changes even if one of them succeeds.
there() { [ "$(ask reader "$jar")" = 200 ] &&
  cmp -s "$t/answer" "$dir/release/fee-rules-$version.jar"; }
reader_cannot_write() { there &&
  [ "$(ask reader -T "$dir/release/fee-rules-$version.jar" "$jar")" = 403 ]; }
no_replacement() { there &&  # Nexus 3.99 answers 409; 400 is a refusal too
  [[ $(ask publisher -T "$dir/release/fee-rules-$version.jar" "$jar") = 40[09] ]]; }
not_admin() { [ "$(ask publisher "$jar")" = 200 ] &&
  [ "$(ask publisher "$NEXUS_URL/service/rest/v1/security/users")" = 403 ]; }
no_password() {
  local secret
  git -C "$dir" rev-parse -q --verify HEAD > /dev/null || return 1
  for secret in "$ADMIN_PASSWORD" "$PUBLISHER_PASSWORD" "$READER_PASSWORD"; do
    [ -n "$secret" ] && [ -z "$(git -C "$dir" log --all --format=%h -S "$secret")" ] || return 1
  done
  [ "$(stat -c %a nexus.env)" = 600 ]; }

check 1 "Nexus is reachable only from this machine, and is not root" safe_place
check 1 "without a password, nobody can download"             closed
check 2 "fees-maven holds the jar and the pom of version $version" same_jar
check 2 "fees-npm holds the Node.js package of version $version"   same_tgz
check 1 "the user reader can download, but not upload"        reader_cannot_write
check 1 "a published version cannot be replaced"              no_replacement
check 1 "the user publisher has no administrator rights"      not_admin
check 1 "no password is in Git, and nexus.env is private"     no_password

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
