#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
# It needs Java 21, Maven and Node.js. If Maven Central cannot be reached, set
# POM_SED to a sed command that chooses plugin versions of the local repository.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
trap 'rm -rf "$t"' EXIT
# GitHub's machines have several Java versions; Java 21 is the oldest that fits.
[ -z "${JAVA_HOME_21_X64:-}" ] || export JAVA_HOME=$JAVA_HOME_21_X64 PATH=$JAVA_HOME_21_X64/bin:$PATH
export GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name ada-dev; git config --global user.email ada@example.com
git config --global advice.detachedHead false
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
new() { rm -rf fee-rules; "$here/start.sh" "${1:-ada-dev}" >/dev/null; [ -z "${POM_SED:-}" ] || sed -i "$POM_SED" fee-rules/java/pom.xml; }
solve() { new "$@"; (cd fee-rules && "$here/solution/release.sh") || echo "the model answer failed"; }
pack() { (cd fee-rules/release && sha256sum -- *.jar *.tgz > SHA256SUMS); }
again() {  # again: commits, moves the tag, builds and collects once more
  (cd fee-rules && rm -f node/*.tgz && v=$(git tag) && git commit -qam change && git tag -fam x "$v" >/dev/null &&
   (cd java && mvn -q -B clean package -DskipTests) && (cd node && npm pack --silent >/dev/null) &&
   cp java/target/fee-rules-1*.jar node/*.tgz release/); pack; }

new; expect 0 "nothing done"
solve; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
sed -i 's/fraction/Fraction/;s/5 weeks/6 weeks/' fee-rules/RULE.md; expect 0 "the rule was changed"
solve; sed -i 's|(late + 6) / 7|late / 7|' fee-rules/java/src/main/java/ng/feesdesk/FeeRules.java; again
expect 6 "the Java fault is still there"
solve; sed -i 's|Math.min(5, \(.*7)\))|\1|' fee-rules/node/fee-rules.js; again
expect 6 "the Node.js fault is still there"
solve; (cd fee-rules/node && npm pkg delete files); again; expect 9 "tests and notes were published"
solve; echo x >> fee-rules/release/SHA256SUMS; expect 9 "damaged list of checksums"
solve; (cd fee-rules && echo "// later" >> node/fee-rules.js && cd node && npm pack --silent >/dev/null && cp ./*.tgz ../release/); pack
expect 9 "built from files that were not committed"
solve; (cd fee-rules && git tag -d "$(git tag)" >/dev/null); expect 7 "no tag"
ok=0; for i in 1 2 3 4 5 6; do solve "user$i"; "$here/check.sh" "user$i" >/dev/null && ok=$((ok + 1)); done
if [ "$ok" = 6 ]; then echo "ok    correct answers for 6 different learners"
else echo "WRONG only $ok of 6 learners pass"; bad=1; fi
exit "$bad"
