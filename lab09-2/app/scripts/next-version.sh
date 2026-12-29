#!/usr/bin/env bash
# Prints the version of this commit. The file VERSION holds the part that people
# decide, for example 1.2. Git tags hold the last number, which rises by itself.
# A commit that already has a version keeps it, however often it is built.
set -euo pipefail
cd "$(dirname "$0")/.."
line=$(tr -d '[:space:]' < VERSION)
newest() {  # newest <options>: the highest tag of this line of versions
  git for-each-ref --count=1 --sort=-version:refname \
    --format='%(refname:short)' "$@" "refs/tags/v$line.*"; }
mine=$(newest --points-at HEAD)
if [ -n "$mine" ]; then echo "${mine#v}"; exit; fi
last=$(newest)
number=${last##*.}
echo "$line.$(( ${number:--1} + 1 ))"
