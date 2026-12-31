#!/usr/bin/env bash
# Author's test of Laboratory 13.1 in a real kind cluster. Needs Docker and the free
# ports 5000 and 8000. THEN=<file> goes on with the tests in that file (Laboratory 13.2).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; keep=${KEEP:-}
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} no_proxy=127.0.0.1,localhost,.localhost
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab12-1/tools.sh" && "$here/tools.sh" || exit 1; fi
finish() { [ -n "$keep" ] || { "$labs/lab12-1/cluster.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; kubectl get pods -A 2>&1 | tail -30; kubectl get events -n fees 2>&1 | tail -15; bad=1; finish; }
expect() {  # expect <laboratory> <score> <description> [username]
  local out got; out=$("$labs/lab$1/check.sh" "${4:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$2" ]; then echo "ok    $1 $3: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check$1-$2.txt"
  else echo "WRONG $1 $3: ${got:-none}, expected $2"; echo "$out"; bad=1; fi; }
settled() { local d; for d in $(kubectl get deploy -o name); do kubectl rollout status "$d" --timeout=240s >/dev/null || stop "$d is not ready"; done; }
keepout() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
says() {  # says <text> <description> <command>: the command must fail with this text
  local answer; answer=$("${@:3}" 2>&1) && { echo "WRONG $2: it was allowed"; bad=1; return; }
  if grep -q "$1" <<<"$answer"; then echo "ok    $2"; [ -z "${OUT:-}" ] || echo "$answer" > "$OUT/${2// /-}.txt"
  else echo "WRONG $2: $answer"; bad=1; fi; }

"$labs/lab12-1/cluster.sh" up >"$t/log" 2>&1 || { cat "$t/log"; stop "cluster.sh"; }
"$labs/lab12-1/images.sh" $u >"$t/log" 2>&1 || { cat "$t/log"; stop "images.sh"; }
cd "$t" || exit 1
expect 13-1 0 "an empty cluster"
"$here/start.sh" $u || stop "start.sh"; cd prod || exit 1; page=http://127.0.0.1:8000
kubectl apply -f namespace.yaml >/dev/null; kubectl config set-context --current --namespace=fees >/dev/null
kubectl create secret generic fees-db --from-literal=DB_PASSWORD="$(openssl rand -hex 12)" >/dev/null
kubectl apply -f config.yaml -f db.yaml >/dev/null || stop "apply"
says "violates PodSecurity" "root pod" kubectl run toolbox --image=redis:8-alpine -- sleep 600
expect 13-1 2 "rules and no program"
cp "$here"/solution/chart/templates/* chart/templates/
helm lint chart -f values/web.yaml | tee "$t/lint"; keepout "$t/lint" lint.txt
kubectl rollout status statefulset/db --timeout=240s >/dev/null || stop "db"
for s in queue api worker web; do helm upgrade --install $s chart -f values/$s.yaml >/dev/null || stop "install $s"; done; settled
helm list > "$t/list"; keepout "$t/list" list.txt
for _ in $(seq 10); do  # the worker needs a moment until it has reached the queue
  curl -s -o /dev/null -d "student=Amina Bello&amount=45000" $page/payments; sleep 4
  curl -s $page/ | grep -q RCT- && break; done
expect 13-1 5 "four releases of 1.3.0"
PAGE=$page "$labs/lab11-2/users.sh" 400 > "$t/users.log" & families=$!; sleep 4
# the rights, and a release with them
cp "$here"/solution/{rights,network}.yaml .; kubectl apply -f rights.yaml >/dev/null; ./account.sh support; ./account.sh deployer
export ADMIN=$KUBECONFIG
says "Forbidden" "support secrets" kubectl --kubeconfig support.config get secrets
says "Forbidden" "support delete" kubectl --kubeconfig support.config delete pod db-0
kubectl --kubeconfig support.config logs deployment/web --tail=1 >/dev/null || { echo "WRONG support cannot read logs"; bad=1; }
says "Forbidden" "deployer elsewhere" kubectl --kubeconfig deployer.config get secrets -n kube-system
sed -i 's/1\.3\.0/1.3.2/' values/{web,api,worker}.yaml; export KUBECONFIG=deployer.config
for s in api worker web; do helm upgrade $s chart -f values/$s.yaml --rollback-on-failure --timeout 3m >/dev/null || stop "upgrade $s"; done
says "has been rolled back" "bad release" helm upgrade web chart -f values/web.yaml --set tag=9.9.9 --rollback-on-failure --timeout 40s
helm history web -o json | python3 -c "
import json, sys
print('REVISION  STATUS      DESCRIPTION')
for r in json.load(sys.stdin): print(f\"{r['revision']:<9} {r['status']:<11} {r['description'][:56]}\")" | tee "$t/history"; keepout "$t/history" history.txt
export KUBECONFIG=$ADMIN; settled
expect 13-1 9 "no rules for the network"
kubectl apply -f network.yaml >/dev/null; sleep 15
expect 13-1 10 "correct answer"; expect 13-1 0 "another learner's work" someone-else
curl -s -o /dev/null -d "student=Zainab&amount=30000" $page/payments; sleep 4
if [ "$(curl -s $page/ | grep -c RCT-)" -ge 2 ]; then echo "ok    payments work behind the rules"; else echo "WRONG payments"; bad=1; fi
kill $families; wrong=$(grep -oE 'failed: [0-9]+' "$t/users.log" | awk '{s += $2} END {print s + 0}')
if [ "$wrong" = 0 ]; then echo "ok    no request failed"; else echo "WRONG $wrong requests failed"; cat "$t/users.log"; bad=1; fi
if [ -z "${THEN:-}" ]; then
  # the Practice Set
  kubectl apply -f "$here/practice/puzzle.yaml" >/dev/null || bad=1
  may() { [ "$(kubectl auth can-i "$3" "$4" -n "$5" --as="$2" 2>/dev/null)" = "$1" ] || { echo "WRONG puzzle: $*"; bad=1; }; }
  may yes chinedu list pods results; may no chinedu list pods fees; may no chinedu get secrets results; may no chinedu delete pods results
  may yes halima get configmaps fees; may yes halima list pods kube-system; may no halima get secrets fees; may no halima create pods results
  may yes tunde create pods results; may no tunde get pods results; may no tunde get secrets results; may no tunde create pods fees
  kubectl -n results create secret generic exam --from-literal=key=1234 >/dev/null
  # shellcheck disable=SC2016
  kubectl -n results run peep --as=tunde --image=redis:8-alpine --overrides='{"spec":{"containers":[{"name":"peep","image":"redis:8-alpine","command":["sh","-c","echo the secret is $key; sleep 300"],"envFrom":[{"secretRef":{"name":"exam"}}]}]}}' >/dev/null
  kubectl -n results wait --for=condition=Ready pod/peep --timeout=90s >/dev/null
  if kubectl -n results logs peep | grep -q "the secret is 1234"; then echo "ok    who may create pods, reaches the secrets"; else echo "WRONG peep"; bad=1; fi
  kubectl delete -f "$here/practice/puzzle.yaml" >/dev/null
  helm lint "$here/practice/chart" | tail -n 1
  helm template notice "$here/practice/chart" | { kubectl apply --dry-run=server -f - 2>&1 || true; } | grep -q "cannot unmarshal number" || { echo "WRONG broken chart"; bad=1; }
  # the planted fault: Helm is content, and pods are missing
  helm upgrade web chart -f values/web.yaml --set replicas=20 | grep STATUS; sleep 15
  kubectl get events --field-selector reason=FailedCreate -o custom-columns=MESSAGE:.message --no-headers | grep -m1 'exceeded quota' | sed 's/.*Error creating/Error creating/' | tee "$t/quota"
  grep -q "exceeded quota" "$t/quota" || { echo "WRONG no quota message"; bad=1; }; keepout "$t/quota" quota.txt
  kubectl get deployment web | tee "$t/web"; keepout "$t/web" fault.txt
  expect 13-1 9 "the planted fault"
  helm rollback web --wait >/dev/null || bad=1; settled; sleep 6; expect 13-1 10 "taken back"
  kubectl create rolebinding easy --clusterrole=edit --serviceaccount=fees:support >/dev/null; expect 13-1 9 "support may do too much"
  kubectl delete rolebinding easy >/dev/null
  kubectl create clusterrolebinding easy --clusterrole=cluster-admin --serviceaccount=fees:deployer >/dev/null; expect 13-1 9 "deployer rules the cluster"
  kubectl delete clusterrolebinding easy >/dev/null
  kubectl label namespace fees pod-security.kubernetes.io/enforce=privileged --overwrite >/dev/null; expect 13-1 9 "root is welcome"
  kubectl label namespace fees pod-security.kubernetes.io/enforce=restricted --overwrite >/dev/null
  sed 's/values: \[api, worker\]/values: [api, worker, web]/' network.yaml | kubectl apply -f - >/dev/null; sleep 15; expect 13-1 9 "the page reaches the data"
  kubectl apply -f network.yaml >/dev/null; sleep 15
  helm uninstall queue >/dev/null; kubectl create deployment queue --image=redis:8-alpine --dry-run=client -o yaml > "$t/q.yaml"; kubectl apply -f "$t/q.yaml" >/dev/null 2>&1; sleep 4
  expect 13-1 7 "a program beside the chart"
  kubectl delete deployment queue >/dev/null; helm upgrade --install queue chart -f values/queue.yaml >/dev/null; settled; sleep 10
  expect 13-1 10 "everything repaired"
else
  # shellcheck disable=SC1090
  . "$THEN"
fi
finish
