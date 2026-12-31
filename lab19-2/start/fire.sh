#!/usr/bin/env bash
# The drill. It destroys the cluster, brings everything back, and holds the clock.
# Run it in the folder gitops. Usage: recovery/fire.sh yes
set -euo pipefail
[ "${1:-}" = yes ] || { echo "This destroys the cluster. Usage: recovery/fire.sh yes"; exit 1; }
labs=${LABS:-$HOME/devops-labs}
k() { kubectl --context kind-devops "$@"; }
sql() { k -n fees exec db-0 -- psql -U fees -d fees -Atc "$1"; }
list="SELECT id || ' ' || md5(student || amount) FROM payments ORDER BY id"
begin=$(date +%s); step() { echo "$(date +%T)  +$(($(date +%s) - begin)) s  $*"; }

sql "$list" > recovery/witness.txt                             # one fingerprint for each payment
before=$(wc -l < recovery/witness.txt); echo "Before the fire: $before payments"
"$labs/lab12-1/cluster.sh" down >/dev/null 2>&1;               step "The cluster is gone"
"$labs/lab18-2/platform.sh" cluster >/dev/null 2>&1;           step "A new, empty cluster"
"$labs/lab18-2/bootstrap.sh" >/dev/null;                       step "Argo CD is there"
"$labs/lab19-2/store.sh" key >/dev/null
k apply -f argocd/apps/platform.yaml >/dev/null                # first only the database
for _ in {1..60}; do k -n fees get statefulset db >/dev/null 2>&1 && break; sleep 2; done
recovery/restore.sh "${SNAPSHOT:-latest}";                     step "The data are back"
k apply -f argocd/root.yaml >/dev/null                         # then everything else
until curl --noproxy '*' -fs -m 5 -o /dev/null http://127.0.0.1:8000/; do sleep 2; done
end=$(date +%s);                                               step "The page opens"

same=$(sql "$list" | grep -cxFf recovery/witness.txt || true)
cat > recovery/drill.toml <<T
begin = $begin
seconds_away = $((end - begin))
payments_before = $before
payments_back = $same
T
echo "Lost: $((before - same)) payments. Away: $(((end - begin) / 60)) min $(((end - begin) % 60)) s."
echo "Written to recovery/drill.toml. Compare it with recovery/goals.toml."
