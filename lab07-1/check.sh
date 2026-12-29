#!/usr/bin/env bash
# Laboratory 7.1: tests your two packages, and builds them again from your tag.
# It changes nothing in your project. It needs no Internet connection.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=$(realpath -m "${2:-fee-rules}")
here=$(cd "$(dirname "$0")" && pwd); score=0
n=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
percent=$((2 + n % 7)); grace=$((3 + n / 7 % 10)); version=1.$((1 + n / 70 % 8)).0
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
"$here/start.sh" "$user" "$t/fresh" > /dev/null
cmp -s "$t/fresh/RULE.md" "$dir/RULE.md" || {
  echo "RULE.md is missing, was changed, or belongs to another username."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }

jar=$dir/release/fee-rules-$version.jar
tgz=$dir/release/feesdesk-fee-rules-$version.tgz
mkdir "$t/npm"; tar xzf "$tgz" -C "$t/npm" 2>/dev/null
java_says() { java -jar "$jar" "$@" 2>/dev/null; }
node_says() { node "$t/npm/package/cli.js" "$@" 2>/dev/null; }

right() {  # right <program>: compares with the rule, worked out here
  local fee days weeks i
  for i in $(seq 12); do
    fee=$((RANDOM * 7 + 1)); days=$((RANDOM % 80))
    [ "$i" = 1 ] && days=$grace; [ "$i" = 2 ] && days=$((grace + 1))
    [ "$i" = 3 ] && days=$((grace + 36)); [ "$i" = 4 ] && days=$((grace + 7))
    weeks=0; [ "$days" -gt "$grace" ] && weeks=$(((days - grace + 6) / 7))
    [ "$weeks" -gt 5 ] && weeks=5
    [ "$("$1" "$fee" "$days")" = $((fee + fee * percent * weeks / 100)) ] || return 1
  done; }
versions() { [ "$(java_says --version)" = "$version" ] && [ "$(node_says --version)" = "$version" ]; }
sums() { [ "$(wc -l < "$dir/release/SHA256SUMS")" -eq 2 ] &&
  (cd "$dir/release" && sha256sum --quiet -c SHA256SUMS && [ -f "$jar" ] && [ -f "$tgz" ]); } 2>/dev/null
clean() { local list; list=$(tar tzf "$tgz" 2>/dev/null | sort | tr '\n' ' ')
  [ "$list" = "package/cli.js package/fee-rules.js package/package.json " ]; }

# Build again from the tag, in a new folder
git clone -q -b "v$version" "$dir" "$t/again" 2>/dev/null
(cd "$t/again/java" && mvn -o -B package) > "$t/mvn.log" 2>&1; java_built=$?
(cd "$t/again/node" && npm test && npm pack) > "$t/npm.log" 2>&1; node_built=$?
tested() {
  local count; count=$(sed -nE 's/.*Tests run: ([0-9]+), Failures: 0, Errors: 0, Skipped: 0$/\1/p' "$t/mvn.log" | tail -1)
  [ "$java_built" = 0 ] && [ "$node_built" = 0 ] && [ "${count:-0}" -ge 4 ] &&
  [ "$(sed -nE 's/^(#|ℹ) pass ([0-9]+)$/\2/p' "$t/npm.log" | tail -1)" -ge 3 ]; } 2>/dev/null
same_jar() { cmp -s "$jar" "$t/again/java/target/${jar##*/}"; }
same_tgz() { cmp -s "$tgz" "$t/again/node/${tgz##*/}"; }

check 2 "the Java package follows the rule"                    right java_says
check 2 "the Node.js package follows the rule"                 right node_says
check 1 "both packages say that they are version $version"        versions
check 1 "SHA256SUMS lists both packages, and is right"         sums
check 1 "the Node.js package holds only what users need"       clean
check 1 "at the tag v$version, 4 Java and 3 Node.js tests pass"    tested
check 1 "the tag builds exactly the same Java package"         same_jar
check 1 "the tag builds exactly the same Node.js package"      same_tgz

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
