#!/usr/bin/env bash
# Laboratory 7.1: creates one project with the same program in Java and Node.js.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-fee-rules}
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
n=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
percent=$((2 + n % 7)); grace=$((3 + n / 7 % 10)); minor=$((1 + n / 70 % 8))
mkdir -p "$dir"/java/src/main/java/ng/feesdesk "$dir"/java/src/test/java/ng/feesdesk \
         "$dir"/node/test
cd "$dir"
cat > RULE.md <<T
# The rule for late payments

- The first $grace days after the date are free (the days of grace).
- After that, every **started** week adds $percent percent of the fee.
- At most 5 weeks are counted.
- Amounts are whole naira. Fractions are cut off.

The first release for $user is 1.$minor.0.
T
cat > java/pom.xml <<'T'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>ng.feesdesk</groupId>
  <artifactId>fee-rules</artifactId>
  <version>0.1.0-SNAPSHOT</version>

  <properties>
    <maven.compiler.release>21</maven.compiler.release>
    <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
    <project.build.outputTimestamp>2026-12-29T00:00:00Z</project.build.outputTimestamp>
  </properties>

  <dependencies>
    <dependency>
      <groupId>org.junit.jupiter</groupId>
      <artifactId>junit-jupiter</artifactId>
      <version>5.14.2</version>
      <scope>test</scope>
    </dependency>
  </dependencies>

  <build>
    <plugins>
      <plugin>
        <artifactId>maven-clean-plugin</artifactId>
        <version>3.2.0</version>
      </plugin>
      <plugin>
        <artifactId>maven-resources-plugin</artifactId>
        <version>3.3.1</version>
      </plugin>
      <plugin>
        <artifactId>maven-compiler-plugin</artifactId>
        <version>3.13.0</version>
      </plugin>
      <plugin>
        <artifactId>maven-surefire-plugin</artifactId>
        <version>3.5.4</version>
      </plugin>
      <plugin>
        <artifactId>maven-jar-plugin</artifactId>
        <version>3.3.0</version>
        <configuration>
          <archive>
            <manifest>
              <mainClass>ng.feesdesk.Main</mainClass>
              <addDefaultImplementationEntries>true</addDefaultImplementationEntries>
            </manifest>
          </archive>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
T
cat > java/src/main/java/ng/feesdesk/FeeRules.java <<T
package ng.feesdesk;

/** Calculates what a student owes. The rule is written in RULE.md. */
public final class FeeRules {
    static final int GRACE_DAYS = $grace;
    static final int PERCENT_PER_WEEK = $percent;
    static final int MOST_WEEKS = 5;

    private FeeRules() {}

    public static long total(long fee, int daysLate) {
        if (fee < 0 || daysLate < 0) {
            throw new IllegalArgumentException("numbers must not be negative");
        }
        int late = Math.max(0, daysLate - GRACE_DAYS);
        int weeks = Math.min(MOST_WEEKS, late / 7);
        return fee + fee * PERCENT_PER_WEEK * weeks / 100;
    }
}
T
cat > java/src/main/java/ng/feesdesk/Main.java <<'T'
package ng.feesdesk;

public final class Main {
    public static void main(String[] args) {
        if (args.length == 1 && args[0].equals("--version")) {
            System.out.println(Main.class.getPackage().getImplementationVersion());
            return;
        }
        try {
            System.out.println(FeeRules.total(
                    Long.parseLong(args[0]), Integer.parseInt(args[1])));
        } catch (IllegalArgumentException | ArrayIndexOutOfBoundsException e) {
            System.err.println("Usage: fee-rules FEE DAYS_LATE");
            System.exit(2);
        }
    }
}
T
cat > java/src/test/java/ng/feesdesk/FeeRulesTest.java <<T
package ng.feesdesk;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import org.junit.jupiter.api.Test;

class FeeRulesTest {
    @Test
    void nothingIsAddedDuringTheDaysOfGrace() {
        assertEquals(10_000, FeeRules.total(10_000, 0));
        assertEquals(10_000, FeeRules.total(10_000, $grace));
    }

    @Test
    void theFirstDayAfterGraceStartsAWeek() {
        assertEquals($((10000 + 100 * percent)), FeeRules.total(10_000, $((grace + 1))));
    }

    @Test
    void negativeNumbersAreRefused() {
        assertThrows(IllegalArgumentException.class,
                () -> FeeRules.total(-1, 0));
    }
}
T
cat > node/package.json <<'T'
{
  "name": "@feesdesk/fee-rules",
  "version": "0.1.0",
  "description": "Calculates what a student owes",
  "license": "MIT",
  "main": "fee-rules.js",
  "bin": { "fee-rules": "cli.js" },
  "scripts": { "test": "node --test" },
  "engines": { "node": ">=18" }
}
T
cat > node/fee-rules.js <<T
'use strict';
// Calculates what a student owes. The rule is written in RULE.md.
const GRACE_DAYS = $grace;
const PERCENT_PER_WEEK = $percent;

function total(fee, daysLate) {
  if (!Number.isInteger(fee) || !Number.isInteger(daysLate) || fee < 0 || daysLate < 0) {
    throw new RangeError('two whole numbers, not negative, are needed');
  }
  const late = Math.max(0, daysLate - GRACE_DAYS);
  const weeks = Math.ceil(late / 7);
  return fee + Math.floor((fee * PERCENT_PER_WEEK * weeks) / 100);
}

module.exports = { total };
T
cat > node/cli.js <<'T'
#!/usr/bin/env node
'use strict';
const { total } = require('./fee-rules.js');
const words = process.argv.slice(2);

if (words[0] === '--version') {
  console.log(require('./package.json').version);
} else {
  try {
    if (words.length !== 2) throw new RangeError('two numbers are needed');
    console.log(total(Number(words[0]), Number(words[1])));
  } catch (error) {
    console.error('Usage: fee-rules FEE DAYS_LATE');
    process.exitCode = 2;
  }
}
T
cat > node/test/fee-rules.test.js <<T
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { total } = require('../fee-rules.js');

test('nothing is added during the days of grace', () => {
  assert.equal(total(10000, 0), 10000);
  assert.equal(total(10000, $grace), 10000);
});

test('the first day after grace starts a week', () => {
  assert.equal(total(10000, $((grace + 1))), $((10000 + 100 * percent)));
});
T
chmod +x node/cli.js
printf 'target/\nnode_modules/\n*.tgz\nrelease/\n' > .gitignore
echo "NOTE=private notes, never publish this file" > node/notes.txt
git init -q
git add .
git -c user.name="Lab Setup" -c user.email=setup@example.com \
    -c commit.gpgsign=false commit -q -m "Begin with the fee rules in two languages"
echo "Your project is in $dir. Read $dir/RULE.md first."
echo "Your first release is 1.$minor.0."
