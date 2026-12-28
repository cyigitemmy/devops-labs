#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
# Needs Docker, free ports 8080 and 5000, and no running fees-desk project.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); u=ada-dev; bad=0; t=$(mktemp -d); cd "$t"
details() {  # what a person needs to see when a case goes wrong
  echo "--- last messages from Docker Compose"; tail -n 25 "$t/compose.log" 2>/dev/null
  (cd fees-desk && docker compose ps -a --format '{{.Service}}: {{.Status}}' && docker compose logs --no-color --tail 8) 2>&1
}
expect() {  # expect <score> <case> [username]
  out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-0}" = "$1" ]; then echo "ok    $2: ${got:-0}/10"
  else echo "WRONG $2: ${got:-0}, expected $1"; echo "$out"; details; bad=1; fi
}
restart() { (cd fees-desk; docker compose down -v; docker compose up -d) >"$t/compose.log" 2>&1; }
fresh() { cp -r "$here"/solution/* fees-desk/; }
"$here/start.sh" $u >/dev/null
expect 0 "nothing done"
fresh
expect 0 "files written, nothing started"
(cd fees-desk; docker compose build) >"$t/compose.log" 2>&1 || {
  echo "WRONG the images could not be built"; tail -n 40 "$t/compose.log"; exit 1; }
sed -i '/db-data:\/var/d' fees-desk/compose.yaml; restart
expect 8 "database volume forgotten"
fresh; sed -i 's/networks: \[front\]/networks: [front, back]/' fees-desk/compose.yaml; restart
expect 9 "web joined to the back network"
fresh; sed -i 's/DB_HOST: db/DB_HOST: localhost/' fees-desk/compose.yaml; restart
expect 0 "database host set to localhost"
fresh; sed -i 's|    build: ./worker|&\n    command: sleep 1d|' fees-desk/compose.yaml; restart
expect 6 "worker running but doing nothing"
fresh; restart
expect 9 "another learner's work" someone-else
expect 10 "correct answer"
(cd fees-desk; docker compose down -v) >/dev/null 2>&1
exit $bad
