#!/usr/bin/env bash
# Author's test of Laboratory 18.2 in a real kind cluster, with the real Argo CD and
# Kyverno. Needs Docker, the internet and the free ports 3001, 5000 and 8000.
# LOAD=<command> brings images into the nodes, if they cannot reach the internet.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0
t=$(mktemp -d); export KUBECONFIG=${KUBECONFIG:-$t/config} GITOPS_KEYS=$t/keys
export no_proxy=127.0.0.1,localhost,.localhost,registry.local NO_PROXY=127.0.0.1,localhost,.localhost,registry.local
export GIT_CONFIG_GLOBAL="$t/gitconfig"; git config --global push.negotiate false
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$labs/lab12-1/tools.sh" && "$labs/lab13-1/tools.sh" || exit 1; fi
finish() { cd /; "$here/platform.sh" down >/dev/null 2>&1; docker rm -fv registry >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | tail -20; kubectl -n argocd get applications 2>&1; bad=1; finish; }
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check18-2-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    18-2 $2: $got/10"; else echo "WRONG 18-2 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
apps() { kubectl -n argocd get applications --no-headers -o custom-columns=N:.metadata.name,S:.status.sync.status,H:.status.health.status,R:.status.sync.revision 2>/dev/null; }
refresh() { kubectl -n argocd annotate applications --all argocd.argoproj.io/refresh=normal --overwrite >/dev/null 2>&1; }
quiet() {  # quiet <number of applications>: until all are in step with the newest commit
  local n begin; begin=$(date +%s); for ((n = 0; n < 100; n++)); do
    [ $((n % 5)) != 0 ] || refresh
    [ "$(apps | grep -c "Synced *Healthy *$(git rev-parse HEAD)")" = "$1" ] && { echo "ok    ${2:-all is quiet}, after $(($(date +%s) - begin)) s"; return; }; sleep 3; done
  echo "WRONG $1 applications are not quiet: ${2:-}"; apps; bad=1; }
commit() { git add -A; git commit -qm "$1"; git push -q 2>/dev/null || stop "push"; }
from() { sed "s/USERNAME/$u/" "$here/solution/$1"; }
version() { kubectl -n fees get deployment web -o jsonpath='{.spec.template.spec.containers[0].image}' | sed 's/.*://'; }
say() { if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: $2, expected $1"; bad=1; fi; }

cd "$t" || exit 1; begin=$(date +%s)
"$here/platform.sh" up $u >"$t/log" 2>&1 || stop "platform.sh up"; echo "ok    the platform, after $(($(date +%s) - begin)) s"
[ -z "${LOAD:-}" ] || $LOAD >/dev/null 2>&1
cd gitops || exit 1; begin=$(date +%s)
"$here/bootstrap.sh" >"$t/log" 2>&1 || stop "bootstrap.sh"; echo "ok    Argo CD and Kyverno, after $(($(date +%s) - begin)) s"
expect 0 "nothing is looked after"
kubectl apply -f argocd/root.yaml >/dev/null; quiet 2 "the root and the platform"
from apps/services.yaml > argocd/apps/services.yaml; commit "Four services"; quiet 6 "Fees Desk runs from Git"
say 200 "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/)" "the page opens"
# the planted fault: prune is missing
printf 'apiVersion: v1\nkind: ConfigMap\nmetadata: { name: experiment, namespace: fees }\ndata: { a: b }\n' > platform/experiment.yaml
commit "An experiment"; quiet 6 "with the experiment"; git rm -q platform/experiment.yaml; commit "The experiment is over"; sleep 5; refresh; sleep 25
if kubectl -n fees get configmap experiment >/dev/null 2>&1; then echo "ok    deleted in Git, and still in the cluster: $(apps | awk '/^platform/ {print $2, $3}')"
else echo "WRONG the experiment is gone"; bad=1; fi
expect 4 "no signatures, and prune is missing"
from apps/platform.yaml > argocd/apps/platform.yaml; commit "Delete what is not in Git"; quiet 6 "with prune"
kubectl -n fees get configmap experiment >/dev/null 2>&1 && { echo "WRONG the experiment is still there"; bad=1; }
# a release, and back
sed -i 's/1\.3\.0/1.3.2/' values/{web,api,worker}.yaml; commit "Release 1.3.2"; quiet 6 "the release"; say 1.3.2 "$(version)" "1.3.2 is live"
git revert --no-edit HEAD >/dev/null; git push -q; quiet 6 "the way back"; say 1.3.0 "$(version)" "1.3.0 is live again"
# signatures
"$here/sign.sh" key >/dev/null 2>&1 || stop "sign.sh key"; "$here/sign.sh" 1.3.0 >/dev/null || stop "sign 1.3.0"; "$here/sign.sh" 1.3.2 || stop "sign 1.3.2"
python3 - start "$GITOPS_KEYS/cosign.pub" <<'P'
import re, sys
text, key = open("later/only-signed.yaml").read(), open(sys.argv[2]).read().split("\n")
text = re.sub(r" {12}-----BEGIN.*?END PUBLIC KEY-----\n", "".join(" " * 12 + line + "\n" for line in key if line), text, flags=re.S)
open("platform/only-signed.yaml", "w").write(text)
P
sed -i 's/1\.3\.0/1.3.2/' values/{web,api,worker}.yaml; commit "Only signed images; release 1.3.2"; quiet 6 "the signed release"
expect 10 "correct answer"; expect 10 "a second time"; expect 0 "another learner's work" someone-else
sed -i 's/1\.3\.2/1.3.1/' values/web.yaml; commit "Release 1.3.1 for the web"; refresh; sleep 45
say 1.3.2 "$(version)" "an image without a signature does not come in, although Git says so"
kubectl -n argocd get application web -o jsonpath='{.status.operationState.message}' | grep -o "This image has no signature of ours" | head -1
kubectl -n argocd get application web -o jsonpath='{.status.operationState.message}' > "$t/refused"; [ -z "${OUT:-}" ] || cp "$t/refused" "$OUT/refused.txt"
say 200 "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/)" "and the page still opens"
git revert --no-edit HEAD >/dev/null; git push -q; quiet 6 "back to the signed one"
# what is not in Git, Argo CD does not see; and a version that does not exist
kubectl -n fees label deployment web team=night >/dev/null; sleep 20
say night "$(kubectl -n fees get deployment web -o jsonpath='{.metadata.labels.team}')" "a label that Git does not know stays"
sed -i 's/1\.3\.2/1.3.9/' values/web.yaml; commit "Release 1.3.9 for the web"; refresh; sleep 60
echo "ok    a version that does not exist: $(apps | awk '/^web/ {print $2, $3}'), $(kubectl -n argocd get application web -o jsonpath='{.status.operationState.message}' | cut -c1-300)"
say 200 "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/)" "and the page still opens"
git revert --no-edit HEAD >/dev/null; git push -q; quiet 6 "back again"; expect 10 "after a refused release"
[ -z "${OUT:-}" ] || kubectl -n argocd get applications > "$OUT/apps.txt"
# weaker answers
cp "$GITOPS_KEYS/database" platform/password.txt; commit "A password"; expect 9 "a password in Git"
# the fire
curl -s -o /dev/null -d 'student=Amina&amount=25000' http://127.0.0.1:8000/payments; say 1 "$(curl -s http://127.0.0.1:8000/ | grep -c Amina)" "a payment"
"$labs/lab12-1/cluster.sh" down >/dev/null 2>&1; begin=$(date +%s); "$here/platform.sh" cluster >"$t/log" 2>&1 || stop "a new cluster"; echo "ok    a new cluster, after $(($(date +%s) - begin)) s"
[ -z "${LOAD:-}" ] || $LOAD >/dev/null 2>&1
begin=$(date +%s); "$here/bootstrap.sh" >"$t/log" 2>&1 || stop "bootstrap.sh again"; kubectl apply -f argocd/root.yaml >/dev/null; quiet 6 "everything is back"
echo "ok    from an empty cluster to Fees Desk: $(($(date +%s) - begin)) s"
say 0 "$(curl -s http://127.0.0.1:8000/ | grep -c Amina)" "but the payment is lost"; expect 9 "after the fire"
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep "devops\|^git"
finish
