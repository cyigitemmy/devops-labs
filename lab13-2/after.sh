# The author's test of Laboratory 13.2. The test of Laboratory 13.1 reads it at its
# end, so that the application is there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here13=$labs/lab13-2; echo "== 13.2"
places() { kubectl get pods -o custom-columns=POD:.metadata.name,NODE:.spec.nodeName; }
# New pods have no measurements in their first minute, and Metrics Server may have had to move, too.
measured() {
  for _ in $(seq 36); do
    if ! kubectl get hpa web --no-headers | grep unknown >/dev/null &&
       [ "$(kubectl top pods --no-headers 2>/dev/null | wc -l)" -ge 4 ]; then return; fi
    sleep 5
  done
}
expect 13-2 2 "only Laboratory 13.1"
if [ -n "${METRICS:-}" ]; then kubectl apply -f "$METRICS" >/dev/null; kubectl -n kube-system rollout status deployment metrics-server --timeout=180s
else "$here13/metrics.sh" >"$t/log" 2>&1 || { tail "$t/log"; stop "metrics.sh"; }; fi
for _ in $(seq 24); do kubectl top pods >"$t/top" 2>/dev/null && [ "$(wc -l < "$t/top")" -ge 8 ] && break; sleep 5; done
cat "$t/top"; keepout "$t/top" top.txt; expect 13-2 3 "measured"
PAGE=$page "$labs/lab11-2/users.sh" 900 > "$t/users.log" & families=$!
cp "$here13"/solution/values/* values/
( for _ in $(seq 60); do kubectl get deployment web --no-headers; sleep 1; done ) > "$t/takeover" &
for s in api web; do helm upgrade $s chart -f values/$s.yaml --rollback-on-failure --timeout 3m >/dev/null || stop "upgrade $s"; done; settled
measured
awk '{print $2}' "$t/takeover" | uniq -c | awk '{print $2, "for", $1, "s"}' | tee "$t/take"; keepout "$t/take" takeover.txt
expect 13-2 6 "an autoscaler that has had no work"
"$here13/load.sh" 90 > "$t/load" & load=$!
for i in $(seq 0 15 240); do printf '%4s s  ' "$i"; kubectl get hpa web --no-headers | awk '{print $4, $7}'; sleep 14; done | tee "$t/hpa"; keepout "$t/hpa" hpa.txt
wait $load; cat "$t/load"; keepout "$t/load" load.txt; settled
expect 13-2 8 "up and down again"
# maintenance
kubectl create pdb coredns -n kube-system --selector=k8s-app=kube-dns --min-available=1 >/dev/null; sleep 3; expect 13-2 9 "a budget for the DNS"
keeps=$(kubectl get pod db-0 -o jsonpath='{.spec.nodeName}'); node=$(kubectl get nodes -o name | grep worker | grep -v "/$keeps\$" | cut -d/ -f2)
kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data > "$t/drain" 2>&1 || { cat "$t/drain"; stop "drain"; }
sed 's/^Warning/W&/; /^WWarning/d' "$t/drain" | tee "$t/drained"; keepout "$t/drained" drain.txt
kubectl get nodes; settled; sleep 35; measured
expect 13-2 10 "correct answer"; expect 13-2 0 "another learner's work" someone-else
kill $families; wrong=$(grep -oE 'failed: [0-9]+' "$t/users.log" | awk '{s += $2} END {print s + 0}')
if [ "$wrong" = 0 ]; then echo "ok    no request failed, $(grep -oE '1\.3\.2: [0-9]+' "$t/users.log" | awk '{s += $2} END {print s}') were answered"; else echo "WRONG $wrong requests failed"; cat "$t/users.log"; bad=1; fi
kubectl uncordon "$node" >/dev/null; sleep 5; measured; settled; expect 13-2 9 "the node is open again"
places | tee "$t/back"; keepout "$t/back" back.txt
kubectl rollout restart deployment/web deployment/api >/dev/null; settled; sleep 8; places | tee "$t/spread"; keepout "$t/spread" spread.txt
for s in web api; do
  if [ "$(grep "^$s-" "$t/spread" | awk '{print $2}' | sort -u | wc -l)" = 2 ]; then echo "ok    $s is on both workers"; else echo "WRONG $s is on one worker"; bad=1; fi; done
# the planted fault: a budget that allows nothing
helm upgrade api chart -f values/api.yaml --set spare=2 >/dev/null; sleep 5; measured; kubectl get pdb | tee "$t/pdb"; keepout "$t/pdb" pdb.txt
expect 13-2 8 "the planted fault"
node=$(kubectl get pods -l app=api -o jsonpath='{.items[0].spec.nodeName}')
says "global timeout reached" "the drain hangs" kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=30s
kubectl uncordon "$node" >/dev/null; helm rollback api >/dev/null; settled
kubectl get nodes; kubectl get pods
