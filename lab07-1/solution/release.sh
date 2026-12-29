#!/usr/bin/env bash
# Model answer to Laboratory 7.1. Run it in the folder fee-rules.
set -euo pipefail
version=$(sed -n 's/^The first release for .* is \(.*\)\.$/\1/p' RULE.md)
grace=$(sed -n 's/.*GRACE_DAYS = \([0-9]*\);/\1/p' node/fee-rules.js)
percent=$(sed -n 's/.*PERCENT_PER_WEEK = \([0-9]*\);/\1/p' node/fee-rules.js)
most=$((10000 + 500 * percent))

# 1. The fault that a test had found: every started week counts
sed -i 's|late / 7)|(late + 6) / 7)|' java/src/main/java/ng/feesdesk/FeeRules.java
# 2. A test for the longest delay, in both languages. In Node.js it fails ...
sed -i '$d' java/src/test/java/ng/feesdesk/FeeRulesTest.java
cat >> java/src/test/java/ng/feesdesk/FeeRulesTest.java <<T

    @Test
    void atMostFiveWeeksAreCounted() {
        assertEquals($most, FeeRules.total(10_000, $((grace + 35))));
        assertEquals($most, FeeRules.total(10_000, $((grace + 36))));
    }
}
T
cat >> node/test/fee-rules.test.js <<T

test('at most five weeks are counted', () => {
  assert.equal(total(10000, $((grace + 35))), $most);
  assert.equal(total(10000, $((grace + 36))), $most);
});
T
# ... until the rule is complete there as well
sed -i "s|Math.ceil(late / 7)|Math.min(5, Math.ceil(late / 7))|" node/fee-rules.js

# 3. Publish only what users need, and set the version
sed -i 's|  "main":|  "files": ["cli.js", "fee-rules.js"],\n  "main":|' node/package.json
sed -i "s|0.1.0-SNAPSHOT|$version|" java/pom.xml
(cd node && npm version "$version" --no-git-tag-version > /dev/null)

# 4. Commit, tag, build and collect
git add .
git commit -q -m "Release $version"
git tag -a "v$version" -m "Fee rules $version"
(cd java && mvn -q -B clean package)
(cd node && npm test > /dev/null && npm pack --silent > /dev/null)
mkdir -p release
cp "java/target/fee-rules-$version.jar" node/feesdesk-fee-rules-"$version".tgz release/
cd release
sha256sum -- *.jar *.tgz > SHA256SUMS
