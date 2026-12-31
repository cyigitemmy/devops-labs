#!/usr/bin/env bash
# Author's test of Laboratory 12.1 in a real kind cluster. Needs Docker and the free
# ports 5000 and 8000. THEN=<file> goes on with the tests in that file (Laboratory 12.2).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; keep=${KEEP:-}
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} no_proxy=127.0.0.1,localhost,.localhost
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$here/tools.sh" || exit 1; fi
finish() { [ -n "$keep" ] || { "$here/cluster.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; kubectl get pods -A 2>&1 | tail -30; kubectl get events -n fees 2>&1 | tail -15; bad=1; finish; }
expect() {  # expect <laboratory> <score> <description> [username]
  local out got; out=$("$labs/lab$1/check.sh" "${4:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$2" ]; then echo "ok    $1 $3: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check$1-$2.txt"
  else echo "WRONG $1 $3: ${got:-none}, expected $2"; echo "$out"; bad=1; fi; }
settled() { local d; for d in $(kubectl get deploy -o name); do kubectl rollout status "$d" --timeout=240s >/dev/null || stop "$d is not ready"; done; }

"$here/cluster.sh" up >"$t/log" 2>&1 || { cat "$t/log"; stop "cluster.sh"; }
"$here/images.sh" $u >"$t/log" 2>&1 || { cat "$t/log"; stop "images.sh"; }
[ "$(kubectl get nodes --no-headers | grep -cw Ready)" = 3 ] || stop "three nodes"
cd "$t" || exit 1
expect 12-1 0 "an empty cluster"
"$here/start.sh" $u || stop "start.sh"
cp "$here"/solution/*.yaml k8s/; page=http://127.0.0.1:8000
kubectl create namespace fees >/dev/null; kubectl config set-context --current --namespace=fees >/dev/null
kubectl create secret generic fees-db --from-literal=DB_PASSWORD="$(openssl rand -hex 12)" >/dev/null
kubectl apply -f k8s/ >/dev/null || stop "apply"; settled
[ "$(kubectl get pods -l app=api -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')" -ge 1 ] && echo "ok    api crashed until the database was there"
expect 12-1 7 "version 1.3.0, no payment"
PAGE=$page "$labs/lab11-2/users.sh" 400 > "$t/users.log" & families=$!; sleep 6
kubectl delete pod "$(kubectl get pods -l app=web -o jsonpath='{.items[0].metadata.name}')" >/dev/null; settled
sed -i 's/1\.3\.0/1.3.2/' k8s/{web,api,worker}.yaml; kubectl apply -f k8s/ >/dev/null; settled; sleep 6   # the old pods say goodbye
expect 12-1 9 "no release was taken back"
kubectl set image deployment/web web=localhost:5000/fees-web:9.9.9 >/dev/null; sleep 12
expect 12-1 8 "the bad release hangs"
kubectl apply -f k8s/web.yaml >/dev/null; settled; sleep 6
kill $families; wrong=$(grep -oE 'failed: [0-9]+' "$t/users.log" | awk '{s += $2} END {print s + 0}')
if [ "$wrong" = 0 ]; then echo "ok    no request failed"; else echo "WRONG $wrong requests failed"; cat "$t/users.log"; bad=1; fi
[ -z "${OUT:-}" ] || cp "$t/users.log" "$OUT/users12-1.log"
expect 12-1 10 "correct answer"; expect 12-1 0 "another learner's work" someone-else
if [ -z "${THEN:-}" ]; then
  weak() {  # weak <score> <description> <file> <python: change the text s>
    python3 -c "import sys; s = sys.stdin.read(); o = s; s = $4; assert s != o; print(s)" < "k8s/$3" > "$t/weak.yaml" || bad=1
    kubectl apply -f "$t/weak.yaml" >/dev/null || bad=1; settled; sleep 6; expect 12-1 "$1" "$2"
    kubectl apply -f k8s/ >/dev/null; settled; sleep 6; }
  weak 9 "liveness asks the database" api.yaml "s.replace('tcpSocket: { port: 8081 }', 'httpGet: { path: /health, port: 8081 }')"
  weak 9 "no limit for memory" worker.yaml "s.replace('limits: { memory: 128Mi }', 'limits: {}')"
  weak 9 "a second door" api.yaml "s.replace('  selector: { app: api }', '  type: NodePort\n  selector: { app: api }')"
  weak 8 "two web pods only" web.yaml "s.replace('replicas: 3', 'replicas: 2')"
  kubectl patch service web -p '{"spec":{"selector":{"app":"wep"}}}' >/dev/null; sleep 3; expect 12-1 7 "the planted fault"
  kubectl patch service web -p '{"spec":{"selector":{"app":"web"}}}' >/dev/null
  kubectl apply -f k8s/ >/dev/null; sleep 2
  kubectl get secret fees-db -o yaml > k8s/secret.yaml; expect 12-1 9 "the password lies in a file"; rm k8s/secret.yaml
  expect 12-1 10 "everything repaired"
# shellcheck disable=SC1090
else . "$THEN"; fi
finish
