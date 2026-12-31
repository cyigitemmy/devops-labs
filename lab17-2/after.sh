# The author's test of Laboratory 17.2. The test of Laboratory 17.1 reads it at its
# end, so that the monitoring is there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here17=$labs/lab17-2; echo "== 17.2"
mails() { kubectl get --raw /api/v1/namespaces/monitoring/services/mail:8025/proxy/api/v1/messages | python3 -c '
import json, sys
for m in reversed(json.load(sys.stdin)["messages"]): print(m["Subject"].split(" (")[0])'; }
"$here17/start.sh" || stop "start.sh"
expect 17-2 0 "nothing measured"
"$here17/families.sh" 3000 > "$t/families" & families=$!
kubectl apply -f monitoring/mail.yaml -f monitoring/page-watch.yaml -f monitoring/logs.yaml >/dev/null || stop "mail"
cp "$here17/solution/alertmanager.yaml" monitoring/values-alerts.yaml; "$here/stack.sh" >"$t/log" 2>&1 || stop "stack.sh"
# version 1.4.0, with measurements
cp "$here17/solution/worker.py" .; "$here17/images.sh" "$u" >"$t/log" 2>&1 || stop "images.sh"
cp "$here17/solution/deployment.yaml" chart/templates/; sed -i 's/1\.3\.2/1.4.0/' values/{api,worker}.yaml; echo "metricsPort: 9100" >> values/worker.yaml
for s in api worker; do helm upgrade $s chart -f values/$s.yaml --rollback-on-failure --timeout 4m >"$t/log" 2>&1 || stop "upgrade $s"; done
kubectl apply -f "$here17/solution/monitor-app.yaml" -f monitoring/rules.yaml >/dev/null || stop "monitor"
wait_for 180 "the worker is measured" 'fees_receipts_total > 0'; wait_for 90 "both APIs are measured" 'count(fees_payments_total > 0) == 2'
expect 17-2 2 "measured"
# the planted fault: the worker is asked about itself
wait_for 120 "the colleague's rule is loaded" 'ALERTS{alertname="Watchdog"}'; sleep 30
kubectl scale deployment/worker --replicas=0 >/dev/null; sleep 150
if [ -z "$(ask 'ALERTS{alertname="ReceiptsWaiting"}')" ]; then echo "ok    150 s without a worker, and no alert: $(ask 'max(fees_receipts_waiting)' | cut -d' ' -f1) are waiting"
else echo "WRONG the colleague's alert fires"; bad=1; fi
# the better rules
kubectl apply -f "$here17/solution/probe.yaml" -f "$here17/solution/rules.yaml" >/dev/null || stop "rules"
wait_for 200 "ReceiptsWaiting fires" 'ALERTS{alertname="ReceiptsWaiting",alertstate="firing"}'
for _ in {1..12}; do mails | grep -q "FIRING:1. ReceiptsWaiting" && break; sleep 5; done; mails
kubectl scale deployment/worker --replicas=1 >/dev/null; wait_gone 120 "and is quiet again" 'ALERTS{alertname="ReceiptsWaiting"}'
for _ in {1..30}; do mails | grep -q "RESOLVED. ReceiptsWaiting" && break; sleep 5; done; mails | tee "$t/mails"; keepout "$t/mails" mails.txt
cp "$here17/solution/panels-service.toml" monitoring/; board monitoring/panels-service.toml
wait_for 120 "the page is watched" 'probe_success == 1'; expect 17-2 10 "correct answer"; expect 17-2 0 "another learner's work" someone-else
# the database is away: who tells the truth?
kubectl scale statefulset/db --replicas=0 >/dev/null; begin=$(date +%s)
for _ in {1..18}; do
  printf '%4s s  %-34s failing: %-5s page: %s\n' $(($(date +%s) - begin)) "$(ask 'ALERTS{alertstate="firing",severity="critical"}' | awk '{print $2}' | sort | xargs)" \
    "$(ask 'sum(rate(fees_api_request_duration_seconds_count{status=~"5.."}[2m])) / sum(rate(fees_api_request_duration_seconds_count[2m]))' | awk '{if ($1 == "nan") print "nan"; else printf "%.2f", $1}')" \
    "$(ask 'probe_success' | cut -d. -f1)"; sleep 14; done | tee "$t/database"; keepout "$t/database" database.txt
expect 17-2 6 "the database is away"
if tail -1 "$t/database" | grep -q "PageDown  *failing: nan"; then echo "ok    only the watcher from outside still tells the truth"; else echo "WRONG the end of the story"; bad=1; fi
kubectl exec -n monitoring deploy/loki -- true >/dev/null 2>&1
kubectl get --raw '/api/v1/namespaces/monitoring/services/loki:3100/proxy/loki/api/v1/query_range?query=%7Bapp%3D%22api%22%7D%20%7C%3D%20%22ERROR%22&limit=3&since=30m' |
  python3 -c 'import json, sys
lines = [v[1].strip() for s in json.load(sys.stdin)["data"]["result"] for v in s["values"]]
print("ok    in the logs:" if lines else "WRONG no log", lines[:1]); sys.exit(not lines)' || bad=1
kubectl scale statefulset/db --replicas=1 >/dev/null; wait_gone 240 "the page is back" 'ALERTS{alertname="PageDown",alertstate="firing"}'
sleep 20; expect 17-2 10 "repaired"
# weaker answers
kubectl apply -f monitoring/rules.yaml >/dev/null; sleep 100; expect 17-2 8 "the colleague's rule again"
kubectl apply -f "$here17/solution/rules.yaml" >/dev/null; kill $families; tail -1 "$t/families"
kubectl top nodes 2>/dev/null; docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep devops
