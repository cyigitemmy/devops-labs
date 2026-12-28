#!/usr/bin/env bash
# Author's test: proves check.sh accepts the right answer and rejects wrong ones.
# Needs Docker, free ports 8080 and 5000, and no running fees-desk project.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); u=ada-dev; bad=0; t=$(mktemp -d); cd "$t"
expect() {  # expect <score> <case> [username]
  out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-0}" = "$1" ]; then echo "ok    $2: ${got:-0}/10"
  else echo "WRONG $2: ${got:-0}, expected $1"; echo "$out"; bad=1; fi
}
fresh() { cp -r "$here"/solution/* fees-desk/; }
redo()  { (cd fees-desk; docker compose up -d --build) >/dev/null 2>&1; }
docker rmi -f localhost:5000/fees-{web,api,worker}:1.1.0 >/dev/null 2>&1
docker run -d --name registry-test -p 127.0.0.1:5000:5000 registry:3 >/dev/null
"$here/../lab05-1/start.sh" $u >/dev/null
cp -r "$here"/../lab05-1/solution/* fees-desk/; redo
expect 0 "Laboratory 5.1 finished, 5.2 not started"
fresh; redo
expect 8 "images built but not pushed"
(cd fees-desk; docker compose push) >/dev/null 2>&1
expect 10 "correct answer"
expect 9 "another learner's work" someone-else
sed -i '/^USER/d' fees-desk/worker/Dockerfile; redo
expect 8 "worker still runs as root"
fresh; cp "$here"/../lab05-1/solution/api/Dockerfile fees-desk/api/; redo
expect 6 "api still uses the single-stage image"
fresh; sed -i 's|^CMD|ENV DB_PASSWORD='"$(sed -n 's/^DB_PASSWORD=//p' fees-desk/.env)"'\nCMD|' fees-desk/web/Dockerfile; redo
expect 9 "password written into a Dockerfile"
(cd fees-desk; docker compose down -v) >/dev/null 2>&1; docker rm -fv registry-test >/dev/null
exit $bad
