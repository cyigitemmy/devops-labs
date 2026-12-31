#!/usr/bin/env bash
# My platform, from an empty machine, with one command. Usage: ./up.sh <username>
# It needs only this folder, the laboratory scripts, and the store with the backups.
set -euo pipefail
user=${1:?Usage: ./up.sh <username>}
master=$(cd "$(dirname "$0")" && pwd); labs=${LABS:-$HOME/devops-labs}
export GITOPS_KEYS=${GITOPS_KEYS:-$HOME/.gitops-lab}
export no_proxy="gitea,jenkins,127.0.0.1,localhost${no_proxy:+,$no_proxy}"
begin=$(date +%s); step() { echo "$(date +%T)  +$((($(date +%s) - begin) / 60)) min  $*"; }

step "1. Jenkins, Gitea, registry, cluster, Argo CD, Kyverno"
"$labs/lab20-1/platform.sh" up "$user" >/dev/null; cd company

send() {  # send <folder> <text>: my files go into this repository, and to Gitea
  cp -r "$master/$1/." "$1/"; git -C "$1" add -A
  git -C "$1" commit -q -m "$2"; git -C "$1" push -q origin HEAD:main; }

step "2. The path for new services"
send path "My path"; git -C path tag -f v1 >/dev/null; git -C path push -q -f origin v1
send template "My template"; cp "$master/new-service" .

step "3. The monitoring"
# First, because step 4 speaks of rules and monitors, and the cluster must know these words
cp -r "$master/monitoring" .; "$labs/lab17-1/stack.sh" >/dev/null
kubectl apply -f monitoring/mail.yaml -f monitoring/page-watch.yaml >/dev/null
for board in panels panels-service; do
  python3 monitoring/dashboard.py monitoring/$board.toml | kubectl apply -f - >/dev/null; done

step "4. What Git says about production"
sed -i 's/{ name: web }\]/{ name: web }, { name: db-pool }, { name: queue-watch }]/' gitops/argocd/apps/fees-desk.yaml
sed "s/name: platform, namespace: argocd/name: monitoring, namespace: argocd/; s/path: platform/path: monitoring/" \
  gitops/argocd/apps/platform.yaml > gitops/argocd/apps/monitoring.yaml
grep -q metricsPort gitops/chart/values.yaml || echo "metricsPort: 0" >> gitops/chart/values.yaml
grep -q metricsPort gitops/values/worker.yaml || echo "metricsPort: 9100" >> gitops/values/worker.yaml
echo "env: { DB_HOST: db-pool }" >> gitops/values/api.yaml
sed -i '0,/pod-security.kubernetes.io\/enforce: restricted/s//&\n    images: signed/' gitops/platform/namespace.yaml

step "5. The store for the backups"
"$labs/lab19-2/store.sh" up >/dev/null; "$labs/lab19-2/image.sh" >/dev/null; "$labs/lab19-2/store.sh" key >/dev/null
kubectl rollout status -n fees statefulset/db --timeout=300s >/dev/null
# First the whole list, then the question. (With "list | grep -q", grep leaves early, list
# ends with an error, pipefail reports it, and the script believes that there is no backup.)
backups=$("$labs/lab19-2/store.sh" list)
if [[ $backups == *fees.dump* ]]; then "$master/recovery/restore.sh"
else echo "There is no backup yet. This is the first time."; fi
send gitops "My platform: pool, backup, measurements, only signed images"

step "6. Fees Desk goes through its own pipeline"
rm -rf ci/fees-desk; cp -r "$master/fees-desk" ci/; cp "$GITOPS_KEYS/cosign.pub" ci/fees-desk/
(cd ci/fees-desk; git init -q -b main; git config user.name "$user"; git config user.email "$user@example.com"
  git config credential.helper "store --file $GITOPS_KEYS/git"; git add -A; git commit -q -m "Fees Desk 2.0"
  git remote add origin "http://gitea:3000/$user/fees-desk.git"; git push -q -u origin main)
(cd ci; "$labs/lab09-2/solution/job.sh" "$user")
until curl -fsS -m 5 -o /dev/null -w '%header{x-version}' http://127.0.0.1:8000/ 2>/dev/null | grep -q '^2\.'; do sleep 5; done

step "7. The first service of another team"
./new-service library --owner library-team --about "Books that a pupil has borrowed" >/dev/null
until kubectl get --raw /api/v1/namespaces/services/services/library:80/proxy/ >/dev/null 2>&1; do sleep 5; done

cat > "$master/rebuild.toml" <<T
begin = $begin
end = $(date +%s)
T
step "Everything is there."
