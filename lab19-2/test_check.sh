#!/usr/bin/env bash
# Author's test of Laboratory 19.2 in a real kind cluster. Needs Docker, the internet and
# the free ports 3001, 5000 and 8000. LOAD=<command> brings images into the nodes, if they
# cannot reach the internet.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$(cd "$here/.." && pwd); u=ada-dev; bad=0
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} GITOPS_KEYS=$t/keys LABS=$labs
export no_proxy=127.0.0.1,localhost,.localhost,registry.local NO_PROXY=127.0.0.1,localhost,.localhost,registry.local
export GIT_CONFIG_GLOBAL="$t/gitconfig"; git config --global push.negotiate false
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab12-1/tools.sh" && "$labs/lab13-1/tools.sh" || exit 1; fi
finish() { cd /; { "$here/store.sh" down; "$labs/lab18-2/platform.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | tail -20; kubectl -n argocd get applications 2>&1; bad=1; finish; }
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check19-2-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    19-2 $2: $got/10"; else echo "WRONG 19-2 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
apps() { kubectl -n argocd get applications --no-headers -o custom-columns=N:.metadata.name,S:.status.sync.status,H:.status.health.status,R:.status.sync.revision 2>/dev/null; }
quiet() { local n; for ((n = 0; n < 100; n++)); do
    [ $((n % 5)) != 0 ] || kubectl -n argocd annotate applications --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null 2>&1
    [ "$(apps | grep -c "Synced *Healthy *$(git rev-parse HEAD)")" = 6 ] && return; sleep 3; done
  echo "WRONG not quiet: $1"; apps; bad=1; }
commit() { git add -A; git commit -qm "$1"; git push -q 2>/dev/null || stop "push"; quiet "$1"; }
pay() { local n; for ((n = 0; n < $1; n++)); do curl --noproxy '*' -s -o /dev/null -d "student=Amina Bello&amount=$((20 + n))000" http://127.0.0.1:8000/payments; done; }
backup() {  # backup <name>: does not wait for the five minutes
  kubectl create job "$1" --from=cronjob/backup -n fees >/dev/null
  for _ in {1..60}; do status=$(kubectl get job "$1" -n fees -o jsonpath='{.status.conditions[?(@.status=="True")].type}'); [[ $status == *Complete* || $status == *Failed* ]] && break; sleep 3; done
  echo "      job $1: $status"; }
keepout() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }

cd "$t" || exit 1; begin=$(date +%s)
if [ -n "${LOAD:-}" ]; then ( until docker exec devops-worker2 crictl info >/dev/null 2>&1; do sleep 2; done; sleep 20; $LOAD ) >/dev/null 2>&1 & fi
"$here/platform.sh" $u >"$t/log" 2>&1 || stop "platform.sh"; echo "ok    the platform, after $(($(date +%s) - begin)) s"
cd gitops || exit 1; expect 0 "nothing done"
pay 20; "$here/start.sh" || stop "start.sh"; commit "The backup of a colleague"
backup first; "$here/store.sh" list | tee "$t/list"; keepout "$t/list" empty.txt
[[ $status == *Complete* ]] && echo "ok    the empty backup is green" || { echo "WRONG $status"; bad=1; }
expect 4 "a green backup with nothing in it"
# better: it fails while the door is closed, and works afterwards
sed '/^---$/,$d' "$here/solution/backup.yaml" > platform/backup.yaml; commit "Do not hide failures"
backup second; [[ $status == *Failed* ]] && echo "ok    now the job says that it cannot" || { echo "WRONG $status"; bad=1; }
kubectl logs -n fees job/second --tail=3 | cut -c1-160
cp "$here/solution/backup.yaml" platform/; commit "Let the backup in"
backup third; kubectl logs -n fees job/third | tail -8; [[ $status == *Complete* ]] || { echo "WRONG $status"; bad=1; }
"$here/store.sh" list | tee "$t/list"; keepout "$t/list" list.txt
expect 7 "a good backup, and no drill"
# the fire
cp "$here/solution/restore.sh" recovery/; sed -i 's/^rpo = 0 /rpo = 10/; s/^rto = 0 /rto = 30/' recovery/goals.toml; commit "Goals, and the way back"
pay 3; recovery/fire.sh yes 2>"$t/log" | tee "$t/fire" || stop "fire.sh"; keepout "$t/fire" fire.txt; [ -s recovery/drill.toml ] || stop "no drill.toml"
cat recovery/drill.toml; quiet "after the fire"; backup fourth
commit "The drill"; expect 10 "correct answer"; expect 0 "another learner's work" someone-else
# weaker answers
sed -i 's/^rpo = 10/rpo = 0 /' recovery/goals.toml; expect 9 "a goal that nobody can reach"; git checkout -q recovery/goals.toml
cp "$GITOPS_KEYS/backup_password" platform/password.txt; git add -A; git commit -qm "So that we do not lose it"; expect 9 "the password lies in Git"; git reset -q --hard HEAD~1
"$here/store.sh" clean | tail -3; "$here/store.sh" list | tail -2
finish
