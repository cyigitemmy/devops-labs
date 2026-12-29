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
fresh() { cp -r "$here"/solution/* fees-desk/; }
# Two steps on purpose: with Compose 2.38.2 and Docker's older image store,
# "up -d --build" builds the new image but can leave the old container running.
redo()  { (cd fees-desk; docker compose build && docker compose up -d) >"$t/compose.log" 2>&1; }
docker rmi -f localhost:5000/fees-{web,api,worker}:1.1.0 >/dev/null 2>&1
docker run -d --name registry-test -p 127.0.0.1:5000:5000 registry:3 >/dev/null
"$here/../lab08-1/start.sh" $u >/dev/null
cp -r "$here"/../lab08-1/solution/* fees-desk/; redo
expect 0 "Laboratory 8.1 finished, 8.2 not started"
fresh; redo
expect 8 "images built but not pushed"
(cd fees-desk; docker compose push) >"$t/compose.log" 2>&1
expect 10 "correct answer"
expect 9 "another learner's work" someone-else
sed -i 's|^EXPOSE 8081|EXPOSE 8081 8082|' fees-desk/api/Dockerfile
(cd fees-desk; docker compose build) >"$t/compose.log" 2>&1
expect 6 "image rebuilt, old container still running"
fresh; (cd fees-desk; docker compose build --no-cache web) >"$t/compose.log" 2>&1; redo
expect 10 "rebuilt again without any change"
sed -i '/^USER/d' fees-desk/worker/Dockerfile; redo
expect 8 "worker still runs as root"
fresh; cp "$here"/../lab08-1/solution/api/Dockerfile fees-desk/api/; redo
expect 6 "api still uses the single-stage image"
fresh; sed -i 's|^CMD|ENV DB_PASSWORD='"$(sed -n 's/^DB_PASSWORD=//p' fees-desk/.env)"'\nCMD|' fees-desk/web/Dockerfile; redo
expect 9 "password written into a Dockerfile"
if [ -n "${GITHUB_ACTIONS:-}" ]; then  # Part 6 and Section 8.4 need the open Internet
  fresh; redo; (cd fees-desk; docker compose push) >"$t/compose.log" 2>&1
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.77.0 image --severity HIGH,CRITICAL \
    --ignore-unfixed localhost:5000/fees-api:1.1.0 >"$t/scan.log" 2>&1 || echo "::warning::Trivy failed"
  tail -n 40 "$t/scan.log"; found=$(grep -m1 '^Total' "$t/scan.log")
  build() { docker buildx build "$@" --platform linux/amd64,linux/arm64 -t localhost:5000/fees-worker:multi --push fees-desk/worker >"$t/multi.log" 2>&1; }
  first="worked at once"; build || { first="needed the emulator: $(grep -m1 -o 'exec format error\|not supported' "$t/multi.log")"
    docker run --privileged --rm tonistiigi/binfmt --install arm64 >/dev/null; build || {  # Docker before version 29 needs a builder of its own
      first="$first, then a new builder"
      docker buildx create --name multi --driver docker-container --driver-opt network=host >/dev/null
      build --builder multi || { echo "::warning::multi-platform build failed"; tail "$t/multi.log"; }; }; }
  docker buildx imagetools inspect localhost:5000/fees-worker:multi | grep 'Platform: *linux'
  echo "::notice title=Chapter 8::Trivy: ${found:-nothing found}; the multi-platform build $first; Docker $(docker version -f '{{.Server.Version}}')"
fi
(cd fees-desk; docker compose down -v) >/dev/null 2>&1; docker rm -fv registry-test >/dev/null
exit $bad
