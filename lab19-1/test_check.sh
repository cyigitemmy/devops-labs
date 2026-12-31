#!/usr/bin/env bash
# Author's test of Laboratory 19.1 in a real kind cluster, with the real monitoring stack
# and the real k6. Needs Docker, the internet and the free ports 5000 and 8000.
# LOAD=<command> brings images into the nodes, if they cannot reach the internet.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; families=${FAMILIES:-300}
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} no_proxy=127.0.0.1,localhost,.localhost
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab12-1/tools.sh" && "$labs/lab13-1/tools.sh" || exit 1; fi
finish() { cd /; { "$labs/lab12-1/cluster.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | tail -30; bad=1; finish; }
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check19-1-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    19-1 $2: $got/10"; else echo "WRONG 19-1 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
ask() { (cd "$labs/lab17-1" && python3 -c 'import sys, ask
for labels, number in ask.query(sys.argv[1]): print(number, labels.get("alertname") or "-")' "$1"); }
wait_for() { local n; for ((n = 0; n < $1; n += 5)); do [ -n "$(ask "$3")" ] && { echo "ok    $2, after $n s"; return; }; sleep 5; done
  echo "WRONG $2: not within $1 s"; bad=1; }
wait_gone() { local n; for ((n = 0; n < $1; n += 5)); do [ -z "$(ask "$3")" ] && { echo "ok    $2, after $n s"; return; }; sleep 5; done
  echo "WRONG $2: not within $1 s"; bad=1; }
rush() { "$here/rush.sh" "$@" > "$t/rush"; ended=$?; sed 's/^/      /' "$t/rush"; [ -z "${OUT:-}" ] || cat "$t/rush" >> "$OUT/rushes.txt"; }
connections() { kubectl exec -n fees db-0 -- psql -U fees -d fees -Atc "SELECT count(*) FROM pg_stat_activity WHERE usename = 'fees'"; }
say() { if eval "$1"; then echo "ok    $2"; else echo "WRONG $2"; bad=1; fi; }

mkdir "$t/work"; cd "$t/work" || exit 1; begin=$(date +%s)
if [ -n "${LOAD:-}" ]; then "$labs/lab12-1/cluster.sh" up >"$t/log" 2>&1; $LOAD >"$t/log" 2>&1; fi
"$here/platform.sh" $u >"$t/log" 2>&1 || stop "platform.sh"; echo "ok    the state of Chapter 17, after $(($(date +%s) - begin)) s"
cd prod || exit 1; "$here/start.sh" || stop "start.sh"
"$labs/lab17-2/families.sh" 5000 > "$t/families" & families_pid=$!
cp "$here/solution/rush.js" reliability/; kubectl apply -f "$here/solution/slo.yaml" >/dev/null || stop "slo.yaml"
wait_for 180 "the rules have answers" 'fees:budget:left'; sleep 45
expect 4 "targets, and quiet days"
# how many can it take?
for n in 25 50 100 200; do rush $n 30; [ $n != 25 ] || say '[ $ended = 0 ]' "a small crowd is served"; done
# A faster computer loses fewer payments, and the alert stays quiet. Then send more families.
burning='ALERTS{alertname="BudgetBurning",alertstate="firing"}'
fires() { local n; for ((n = 0; n < 60; n += 5)); do [ -n "$(ask "$burning")" ] && return; sleep 5; done; return 1; }
while rush "$families"; ! { [ $ended != 0 ] && fires; }; do
  families=$((families + 100)); [ $families -le 800 ] || stop "even 700 families are served"; done
echo "ok    $families families are too many, and BudgetBurning fires"
kubectl logs -n fees -l app=api --since=2m --tail=5000 | grep -oE 'FATAL.*|The connection attempt failed' | sort | uniq -c
echo "      left of the budget: $(ask 'fees:budget:left' | cut -d' ' -f1)"
# the pool
cp "$here/solution/db-pool.yaml" values/; kubectl apply -f "$here/solution/network-pool.yaml" >/dev/null
helm upgrade --install db-pool chart -f values/db-pool.yaml --wait --timeout 4m >"$t/log" 2>&1 || stop "db-pool"
echo "env: { DB_HOST: db-pool }" >> values/api.yaml
helm upgrade api chart -f values/api.yaml --rollback-on-failure --timeout 4m >"$t/log" 2>&1 || stop "api"
rush "$families" & rushing=$!; sleep 40; echo "      connections in the database: $(connections)"; wait $rushing
rush "$families"; say '[ $ended = 0 ]' "the same families are served"
wait_gone 400 "the alert is quiet again" "$burning"
expect 9 "no report yet"; cp "$here/solution/postmortem.md" reliability/
expect 10 "correct answer"; expect 0 "another learner's work" someone-else
kubectl -n monitoring get secret grafana-admin >/dev/null; echo "      left of the budget: $(ask 'fees:budget:left' | cut -d' ' -f1)"
# the planted fault: a narrow door
sed -i 's/MAX_CLIENT_CONN: "1000"/MAX_CLIENT_CONN: "40"/' values/db-pool.yaml
helm upgrade db-pool chart -f values/db-pool.yaml --wait --timeout 4m >/dev/null || bad=1
rush "$families"; say '[ $ended != 0 ]' "the narrow door sends families away"
kubectl logs -n fees -l app=api --since=2m --tail=5000 | grep -oE 'FATAL.*' | sort | uniq -c
kill $families_pid; tail -1 "$t/families"
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep devops
finish
