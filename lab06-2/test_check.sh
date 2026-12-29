#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
api=""; trap '[ -n "$api" ] && kill "$api" 2>/dev/null; rm -rf "$t"' EXIT
export GIT_CONFIG_GLOBAL="$t/config" PYTHONDONTWRITEBYTECODE=1 no_proxy=127.0.0.1
git config --global user.name ada-dev; git config --global user.email ada@example.com
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
save() { git -C register init -q 2>/dev/null; git -C register add -A; git -C register commit -qm "Add the register report" 2>/dev/null; }

"$here/start.sh" ada-dev >/dev/null; expect 0 "nothing done"
cp -r "$here"/solution/* register/; python3 -m venv register/.venv
register/.venv/bin/pip install -q -e 'register[test]' || exit 1
python3 "$here/api.py" ada-dev > api.log & api=$!; sleep 1
(cd register && . ./.env && .venv/bin/register-report --output report.json >/dev/null)
save; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
S=register/src/register_report
try() {  # try <score> <case> <file> <sed command>
  cp "$S/$3" keep; sed -i "$4" "$S/$3"; cmp -s keep "$S/$3" && { echo "WRONG $2: nothing changed"; bad=1; }
  expect "$1" "$2"; cp keep "$S/$3"; }
try 6 "only the first page" client.py 's/page = answer\["next_page"\]/page = None/'
try 5 "a 503 is final" client.py 's/{429, 502, 503, 504}/set()/'
try 8 "does not wait before the next try" client.py 's/time.sleep(wait)/pass/'
try 9 "a wrong token is tried again" client.py 's/{429,/{401, 429,/'
try 9 "no timeout" client.py 's/timeout=self.timeout/timeout=None/'
try 9 "the token is written to the log" client.py 's/log.info("received %d servers", len(found))/log.info("%s", self.session.headers)/'
try 7 "wrong at the limit itself" report.py 's/age.days > max/age.days >= max/'
try 9 "always exit status 0" cli.py 's/return 1 if problems else 0/return 0/'
git -C register add -f .env; save; expect 9 "the token was committed"
exit "$bad"
