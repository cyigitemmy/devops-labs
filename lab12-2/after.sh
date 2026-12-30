# The author's test of Laboratory 12.2. The test of Laboratory 12.1 reads it at its
# end, so that the application is there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here12=$labs/lab12-2; echo "== 12.2"
eg=${GATEWAY:-https://github.com/envoyproxy/gateway/releases/download/v1.10.1/install.yaml}
pay() { curl -s -o /dev/null -d "student=$1&amount=$2" "$page/payments"; }
expect 12-2 1 "only Laboratory 12.1"
"$here12/start.sh" || stop "start.sh 12.2"
# the loss
[ "$(curl -s $page/ | grep -c RCT-)" = 3 ] || { echo "WRONG three payments"; bad=1; }
kubectl delete pod -l app=db >/dev/null; settled; sleep 6
[ "$(curl -s -o /dev/null -w '%{http_code}' $page/)" = 502 ] && echo "ok    all pods run, and the page is broken" || { echo "WRONG no loss"; bad=1; }
# the disk
kubectl delete -f k8s/db.yaml >/dev/null; cp "$here12/solution/db.yaml" k8s/; kubectl apply -f k8s/db.yaml >/dev/null
kubectl rollout status statefulset/db --timeout=240s >/dev/null || stop "statefulset"
kubectl rollout restart deployment/api >/dev/null; settled; sleep 8
pay "Amina Bello" 45000; pay Zainab 30000; sleep 3
expect 12-2 3 "a disk, never tried"
kubectl delete pod db-0 >/dev/null; kubectl rollout status statefulset/db --timeout=120s >/dev/null; sleep 35   # Java remembers the old address for 30 seconds
[ "$(curl -s $page/ | grep -c RCT-)" = 2 ] && echo "ok    the payments are there again" || { echo "WRONG payments"; bad=1; }
expect 12-2 4 "the data have survived"
kubectl apply -f k8s/backup.yaml >/dev/null; expect 12-2 5 "a plan, and no backup"
kubectl create job --from=cronjob/backup backup-now >/dev/null
kubectl wait --for=condition=Complete job/backup-now --timeout=180s >/dev/null || stop "backup"
kubectl logs job/backup-now | grep -E '[0-9]{4} .*\.sql' || { echo "WRONG backup"; bad=1; }
expect 12-2 6 "backup"
# the planted fault
node=$(kubectl get pod db-0 -o jsonpath='{.spec.nodeName}'); kubectl cordon "$node" >/dev/null; kubectl delete pod db-0 >/dev/null; sleep 6
[ "$(kubectl get pod db-0 -o jsonpath='{.status.phase}')" = Pending ] && echo "ok    the database waits for its node" || { echo "WRONG not pending"; bad=1; }
kubectl uncordon "$node" >/dev/null; kubectl rollout status statefulset/db --timeout=120s >/dev/null
# the door
kubectl create namespace envoy-gateway-system >/dev/null 2>&1
kubectl apply --server-side -f "$eg" >"$t/log" 2>&1 || { tail "$t/log"; stop "install the gateway"; }
kubectl -n envoy-gateway-system wait --timeout=5m deployment/envoy-gateway --for=condition=Available >/dev/null || stop "gateway"
sed -i 's/type: NodePort/type: ClusterIP/; s/, nodePort: 30080//' k8s/web.yaml
kubectl apply -f k8s/web.yaml -f k8s/gateway.yaml -f k8s/next.yaml >/dev/null || stop "apply the gateway"
kubectl wait --for=condition=Programmed gateway/main --timeout=5m >/dev/null || stop "programmed"; settled
expect 12-2 8 "a door without a route"
cp "$here12/solution/routes.yaml" k8s/; kubectl apply -f k8s/routes.yaml >/dev/null; sleep 6
expect 12-2 10 "correct answer"; expect 12-2 0 "another learner's work" someone-else
curl -s -o /dev/null -w 'next, with a search: %{http_code}\n' 'http://next.localhost:8000/?family=Bello'
PAGE=http://fees.localhost:8000 "$labs/lab11-2/users.sh" 50 > "$t/users.log" & sleep 9
sed 's/weight: 100/weight: 60/; s/weight: 0 /weight: 40 /' k8s/routes.yaml | kubectl apply -f - >/dev/null; sleep 11
expect 12-2 9 "families still meet the next version"
kubectl apply -f k8s/routes.yaml >/dev/null; sleep 6; kubectl rollout restart deployment/web >/dev/null; settled; wait
[ -z "${OUT:-}" ] || cp "$t/users.log" "$OUT/users12-2.log"
grep -q "1.3.1: " "$t/users.log" && [ "$(tail -n 4 "$t/users.log" | grep -c 'failed: 0 .*1.3.2')" = 3 ] && echo "ok    traffic by weight, and back" || { echo "WRONG"; cat "$t/users.log"; bad=1; }
kubectl patch service web -p '{"spec":{"type":"NodePort"}}' >/dev/null; expect 12-2 9 "web has a door of its own again"
kubectl apply -f k8s/web.yaml >/dev/null; expect 12-2 10 "repaired"
