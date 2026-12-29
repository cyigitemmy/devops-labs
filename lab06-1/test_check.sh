#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
trap 'rm -rf "$t"' EXIT
export GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name ada-dev; git config --global user.email ada@example.com
python3 -m venv "$t/venv" && "$t/venv/bin/pip" install -q pytest==9.2.0 || exit 1
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
new() { rm -rf loganalyser; "$here/start.sh" "${1:-ada-dev}" >/dev/null; ln -s "$t/venv" loganalyser/.venv; sed -i 's/^\.venv\/$/.venv/' loganalyser/.gitignore; }
save() { git -C loganalyser init -q 2>/dev/null; git -C loganalyser add -A; git -C loganalyser commit -qm "Add the log analyser"; }
solve() { new "$@"; cp -r "$here"/solution/* loganalyser/; save; }
edit() { sed -i "$1" loganalyser/analyse.py; save; }

new; expect 0 "nothing done"
solve; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
solve; echo >> loganalyser/access.log; expect 0 "the log was changed"
solve; edit 's/, errors="replace"//'; expect 4 "stops at a line that is not text"
solve; edit 's/path.split("?")\[0\]/path/'; expect 4 "counts /fees?id=7 as another page"
solve; edit 's/            damaged += 1/            pass/'; expect 3 "damaged lines are not counted"
solve; edit 's/ if requests else 0.0//'; expect 6 "divides by zero with an empty log"
solve; edit 's/except OSError/except ValueError/'; expect 9 "a missing file gives a traceback"
solve; edit 's/> limit:/>= limit:/'; expect 9 "wrong at the limit itself"
solve; printf 'def test_%s():\n    assert True\n' one two three four > loganalyser/tests/test_analyse.py; save; expect 9 "tests that test nothing"
solve; rm loganalyser/tests/*; save; expect 7 "no tests"
solve; rm -rf loganalyser/.git; expect 9 "not committed"
solve; printf '__pycache__/\n' > loganalyser/.gitignore; save; expect 9 "the virtual environment was committed"
ok=0; for i in $(seq 15); do solve "user$i"; "$here/check.sh" "user$i" >/dev/null && ok=$((ok + 1)); done
if [ "$ok" = 15 ]; then echo "ok    correct answers for 15 different learners"
else echo "WRONG only $ok of 15 learners pass"; bad=1; fi
exit "$bad"
