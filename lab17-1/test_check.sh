#!/usr/bin/env bash
# Author's test of Laboratory 17.1 in a real kind cluster, with the official monitoring
# stack. Needs Docker, the internet and the free ports 5000 and 8000.
# THEN=<file> goes on with the tests in that file (Laboratory 17.2). LOAD=<command> brings
# images into the nodes, if they cannot reach the internet.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; keep=${KEEP:-}
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} no_proxy=127.0.0.1,localhost,.localhost
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab12-1/tools.sh" && "$labs/lab13-1/tools.sh" || exit 1; fi
finish() { [ -n "$keep" ] || { "$labs/lab12-1/cluster.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | tail -30; bad=1; finish; }
keepout() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
expect() {  # expect <laboratory> <score> <description> [username]
  local out got; out=$("$labs/lab$1/check.sh" "${4:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$2" ]; then echo "ok    $1 $3: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check$1-$2.txt"
  else echo "WRONG $1 $3: ${got:-none}, expected $2"; echo "$out"; bad=1; fi; }
ask() { (cd "$labs/lab17-1" && python3 -c 'import sys, ask
for labels, number in ask.query(sys.argv[1]): print(number, labels.get("alertname") or labels.get("job") or "-")' "$1"); }
wait_for() {  # wait_for <seconds> <description> <question>: until Prometheus has an answer
  local n; for ((n = 0; n < $1; n += 5)); do [ -n "$(ask "$3")" ] && { echo "ok    $2, after $n s"; return; }; sleep 5; done
  echo "WRONG $2: not within $1 s"; bad=1; }
wait_gone() { local n; for ((n = 0; n < $1; n += 5)); do [ -z "$(ask "$3")" ] && { echo "ok    $2, after $n s"; return; }; sleep 5; done
  echo "WRONG $2: not within $1 s"; ask "$3"; bad=1; }
board() { python3 monitoring/dashboard.py "$1" | kubectl apply -f - >/dev/null || stop "dashboard $1"; }

mkdir "$t/work"; cd "$t/work" || exit 1
if [ -n "${LOAD:-}" ]; then "$labs/lab12-1/cluster.sh" up >"$t/log" 2>&1; $LOAD >"$t/log" 2>&1; fi
"$here/app.sh" $u >"$t/log" 2>&1 || stop "app.sh"; cd prod || exit 1; tail -5 "$t/log" | cut -f1,5,6
expect 17-1 0 "no monitoring"
"$here/start.sh" $u || stop "start.sh"
begin=$(date +%s); "$here/stack.sh" >"$t/log" 2>&1 || stop "stack.sh"; echo "ok    the stack is there after $(($(date +%s) - begin)) s"
kubectl get pods -n monitoring | tee "$t/pods"; keepout "$t/pods" pods.txt
wait_for 120 "the first targets" 'up{job="kubelet"} == 1'; sleep 30
ask 'count by (job) (up == 0)' | tee "$t/down"; [ "$(wc -l < "$t/down")" = 4 ] || { echo "WRONG not four jobs are down"; bad=1; }
expect 17-1 2 "as it was installed"
cp "$here/solution/values.yaml" monitoring/; "$here/stack.sh" >"$t/log" 2>&1 || stop "stack.sh again"
wait_gone 360 "no target is down" 'up == 0'; expect 17-1 4 "only what the chart brings"
# the queue: first behind the closed door
cp "$here/solution/queue-watch.yaml" values/; helm install queue-watch chart -f values/queue-watch.yaml --wait --timeout 3m >/dev/null || stop "queue-watch"
kubectl apply -f "$here/solution/monitor-queue.yaml" >/dev/null || stop "monitor"
wait_for 180 "the door is closed for Prometheus" 'up{job="fees/queue-watch"} == 0'; expect 17-1 2 "nobody may come in"
kubectl apply -f "$here/solution/network-monitoring.yaml" >/dev/null
wait_for 120 "the queue is measured" 'redis_up == 1'; expect 17-1 6 "no dashboard yet"
cp "$here/solution/panels.toml" monitoring/; board monitoring/panels.toml; sleep 100
expect 17-1 10 "correct answer"; expect 17-1 0 "another learner's work" someone-else
# weaker answers
kubectl patch networkpolicy measurements -n fees --type=json -p '[{"op":"remove","path":"/spec/ingress/0/from"}]' >/dev/null; expect 17-1 8 "the door is open for everybody"
kubectl apply -f "$here/solution/network-monitoring.yaml" >/dev/null
sed 's/^\/ max by (pod) (/* max by (pod) (/' "$here/solution/panels.toml" > monitoring/panels.toml; board monitoring/panels.toml; expect 17-1 9 "memory times limit"
cp "$here/solution/panels.toml" monitoring/; board monitoring/panels.toml
if [ -z "${THEN:-}" ]; then
  # the planted fault: a monitor whose label fits nobody
  sed 's/app: queue-watch } }/app: queue_watch } }/' "$here/solution/monitor-queue.yaml" | kubectl apply -f - >/dev/null
  wait_gone 180 "the target is gone without an error" 'up{job="fees/queue-watch"}'; sleep 5; expect 17-1 8 "the planted fault"
  kubectl apply -f "$here/solution/monitor-queue.yaml" >/dev/null; wait_for 180 "repaired" 'redis_up == 1'; sleep 20; expect 17-1 10 "everything back"
else
  # shellcheck source=/dev/null
  . "$THEN"; fi
finish
