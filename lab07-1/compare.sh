#!/usr/bin/env bash
# Laboratory 7.1: asks both programs the same questions and compares the answers.
# Run it in the folder fee-rules, after both programs have been built.
set -uo pipefail
jar=$(find java/target -maxdepth 1 -name '*.jar' | head -1)
[ -n "$jar" ] || { echo "Build the Java program first."; exit 2; }
different=0
for days in 0 1 5 10 15 20 30 38 39 45 46 47 48 60 90; do
  a=$(java -jar "$jar" 85000 "$days"); b=$(node node/cli.js 85000 "$days")
  if [ "$a" != "$b" ]; then
    echo "85000 naira, $days days late: Java says $a, Node.js says $b"
    different=$((different + 1))
  fi
done
echo "$different of 15 answers are different."
[ "$different" -eq 0 ]
