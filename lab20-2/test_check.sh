#!/usr/bin/env bash
# Author's test of Laboratory 20.2: everything, from nothing, twice, with six surprises. It
# needs what lab20-1/test_check.sh needs, and 8 GB of memory.
# LOAD=<command> brings images into the nodes. JENKINS_IMAGE=<name> skips a build.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$(cd "$here/.." && pwd); u=ada-dev; bad=0
t=$(mktemp -d); chmod 755 "$t"; export KUBECONFIG=${KUBECONFIG:-$t/config} GITOPS_KEYS=$t/keys LABS=$labs
export no_proxy=gitea,jenkins,127.0.0.1,localhost,.localhost,registry.local
export NO_PROXY=$no_proxy GIT_CONFIG_GLOBAL="$t/gitconfig"; git config --global push.negotiate false
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  "$labs/lab12-1/tools.sh" && "$labs/lab13-1/tools.sh" || exit 1; sudo systemctl start ssh
  [ -z "${JAVA_HOME_21_X64:-}" ] || sudo ln -sf "$JAVA_HOME_21_X64/bin/java" /usr/bin/java; fi
[ -z "${TRIVY_SEED:-}" ] || { sudo mkdir -p /home/jenkins/.cache; sudo cp -r "$TRIVY_SEED/trivy" /home/jenkins/.cache/; sudo chown -R jenkins: /home/jenkins/.cache; }
finish() { cd /; { "$labs/lab19-2/store.sh" down; "$labs/lab20-1/platform.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | grep -v " Running " | tail -20; kubectl -n argocd get applications 2>&1
  curl -s -u "admin:$(cat "$t/keys/owner")" http://jenkins:8088/job/fees/job/main/lastBuild/consoleText 2>/dev/null | tail -25 | cut -c1-200; bad=1; finish; }
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check20-2-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    20-2 $2: $got/10"; else echo "WRONG 20-2 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
up() { [ -z "${LOAD:-}" ] || ( sleep 15; until docker exec devops-worker2 crictl info >/dev/null 2>&1; do sleep 2; done; sleep 20; $LOAD ) >/dev/null 2>&1 &
  ./up.sh $u > "$t/up" 2>"$t/log" & local pid=$! n; for ((n = 0; n < 1500; n += 5)); do kill -0 $pid 2>/dev/null || break; sleep 5; done
  kill $pid 2>/dev/null; cat "$t/up"; [ -s rebuild.toml ] && grep -q "Everything is there" "$t/up" || stop "up.sh"; [ -z "${OUT:-}" ] || cp "$t/up" "$OUT/up.txt"; }
pay() { local n; for ((n = 0; n < $1; n++)); do curl -s -o /dev/null -d "student=Amina Bello&amount=$((20 + n))000" http://127.0.0.1:8000/payments; done; }
settle() { local n; for ((n = 0; n < 100; n++)); do [ $((n % 5)) != 0 ] || kubectl -n argocd annotate applications --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null 2>&1
  kubectl -n argocd get applications --no-headers | grep -v "Synced *Healthy" >/dev/null || return; sleep 3; done; echo "WRONG not quiet"; kubectl -n argocd get applications; bad=1; }
backup() { kubectl create job "$1" --from=cronjob/backup -n fees >/dev/null; kubectl wait --for=condition=Complete "job/$1" -n fees --timeout=120s >/dev/null || { echo "WRONG backup"; kubectl logs -n fees "job/$1"; bad=1; }; }
k() { kubectl -n fees "$@"; }

cd "$t" || exit 1; "$here/start.sh" $u || stop "start.sh"; cd master || exit 1; "$here/solution/build.sh" || stop "build.sh"
up; settle; pay 5; backup one; sleep 45
expect 7 "the first time"
echo "      payments: $(k exec db-0 -- psql -U fees -d fees -Atc 'SELECT count(*) FROM payments')"
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep "devops\|ci-\|store"; free -m | sed -n 2p
"$labs/lab20-1/platform.sh" down; rm -rf company
up; settle; echo "      payments: $(k exec db-0 -- psql -U fees -d fees -Atc 'SELECT count(*) FROM payments')"; backup two; sleep 45
expect 8 "rebuilt, with its memory"
# the surprises, and how one repairs them
repair() {
  case $1 in
    a) k exec db-0 -- psql -U fees -d fees -Atc "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE query LIKE '%pg_sleep%' AND pid <> pg_backend_pid()" >/dev/null ;;
    b) docker start devops-worker devops-worker2 >/dev/null; kubectl wait --for=condition=Ready nodes --all --timeout=180s >/dev/null ;;
    c) (cd company/gitops && git pull -q origin main && git revert --no-edit HEAD >/dev/null && git push -q origin HEAD:main) ;;
    d) recovery/restore.sh ;;
    e) k create secret generic fees-db --from-file=DB_PASSWORD="$GITOPS_KEYS/database" --dry-run=client -o yaml | k apply -f - >/dev/null; k delete pod -l 'app in (api, worker, db-pool)' >/dev/null ;;
    f) k delete quota housekeeping >/dev/null; k rollout restart deployment/web >/dev/null ;;
  esac; }
for kind in a b c d e f; do
  settle; KIND=$kind "$here/surprise.sh" start || { bad=1; break; }
  sleep 25; [ $kind = c ] && { kubectl -n argocd annotate applications --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null; sleep 30; }
  "$here/surprise.sh" 'done' > "$t/state" && { echo "WRONG surprise $kind is no surprise"; bad=1; continue; }; sed 's/^/      /' "$t/state"
  repair $kind; for _ in {1..30}; do kubectl -n argocd annotate applications --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null; sleep 8; "$here/surprise.sh" 'done' > "$t/state" && break; done
  if grep -q "All is well" "$t/state"; then echo "ok    surprise $kind: $(cat "$t/state")"; else echo "WRONG surprise $kind"; cat "$t/state"; bad=1; break; fi; done
expect 9 "no review yet"; cp "$here/solution/review.md" docs/; settle; backup three; expect 10 "correct answer"; expect 0 "another learner's work" someone-else
finish
