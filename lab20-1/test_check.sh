#!/usr/bin/env bash
# Author's test of Laboratory 20.1, with the real Jenkins, Gitea, Argo CD and Kyverno, and a
# real kind cluster. It needs what lab09-1/test_check.sh and lab18-2/test_check.sh need, and
# 6 GB of memory. THEN=<file> goes on with the tests in that file (Laboratory 20.2).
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
finish() { cd /; { [ ! -x "$labs/lab19-2/store.sh" ] || "$labs/lab19-2/store.sh" down; "$here/platform.sh" down; docker rm -fv registry; } >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -20 "$t/log" | cut -c1-250; kubectl get pods -A 2>&1 | grep -v " Running " | tail -20; kubectl -n argocd get applications 2>&1; bad=1; finish; }
say() { if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: $2, expected $1"; bad=1; fi; }
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check20-1-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    20-1 $2: $got/10"; else echo "WRONG 20-1 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
jk() { curl -gfsS -u "admin:$(cat ci/secrets/admin_password)" "http://jenkins:8088/$1"; }
built() {  # built <service> <number>: the result of this build, and its log in $t/build.log
  local n r; for ((n = 0; n < 420; n += 3)); do
    r=$(jk "job/services/job/$1/job/main/$2/api/json?tree=result" 2>/dev/null | sed -n 's/.*"result":"\([A-Z]*\)".*/\1/p')
    [ -z "$r" ] || { jk "job/services/job/$1/job/main/$2/consoleText" > "$t/build.log"; echo "$r"; return; }; sleep 3; done; echo "NOTHING"; }
version() { kubectl get --raw "/api/v1/namespaces/services/services/$1:80/proxy/" 2>/dev/null | sed -n 's/.*"version": "\([0-9.]*\)".*/\1/p'; }
live() {  # live <service> <version>
  local n; for ((n = 0; n < 300; n += 3)); do [ "$(version "$1")" = "$2" ] && { echo "ok    $1 $2 is in production, after $n s"; return; }; sleep 3; done
  echo "WRONG $1 $2 is not in production"; kubectl -n argocd get applications; bad=1; }
send() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; git -C "$1" push -q origin HEAD:main || stop "push $1"; }

cd "$t" || exit 1; begin=$(date +%s)
if [ -n "${LOAD:-}" ]; then ( until docker exec devops-worker2 crictl info >/dev/null 2>&1; do sleep 2; done; sleep 20; $LOAD ) >/dev/null 2>&1 & fi
"$here/platform.sh" up $u >"$t/log" 2>&1 || stop "platform.sh"; echo "ok    the platform, after $(($(date +%s) - begin)) s"
cd company || exit 1
expect 0 "nothing done"
# by hand: the first service, with the path as it was
cp "$here/solution/new-service" new-service
./new-service library --owner library-team --about "Books that a pupil has borrowed" > "$t/log" || stop "new-service"
[ -z "${OUT:-}" ] || cp "$t/log" "$OUT/born.txt"
say SUCCESS "$(built library 1)" "the first pipeline is green"
grep -q "production does not know" "$t/build.log" && echo "ok    but production does not know about it"
sed "s/USERNAME/$u/" "$here/solution/path.sh" > path/resources/path.sh; send path "Tell production"
sed "s/USERNAME/$u/" "$here/solution/catalog.yaml" > gitops/argocd/apps/catalog.yaml; send gitops "The catalog"
git clone -q -c credential.helper="store --file $GITOPS_KEYS/git" http://gitea:3000/services/library.git "$t/library" || stop "clone"
git -C "$t/library" config credential.helper "store --file $GITOPS_KEYS/git"
git -C "$t/library" config user.name $u; git -C "$t/library" config user.email $u@example.com
sed -i 's/"version"/"open": "08:00 to 16:00", "version"/' "$t/library/app.py"; send "$t/library" "Say when the library is open"
say SUCCESS "$(built library 2)" "a change of the team"; live library 1.2
# the planted fault: one bad line in the path stops everybody
cp path/resources/path.sh "$t/good"; sed -i 's/^    gitleaks git/    gitleeks git/' path/resources/path.sh; send path "Tidy up"
echo "" >> "$t/library/README.md"; send "$t/library" "A comma"
say FAILURE "$(built library 3)" "the mistake of the platform team stops the library"
grep -o "gitleeks: command not found" "$t/build.log" | head -1
# better: every service names a version
cp "$t/good" path/resources/path.sh; send path "Repair"; git -C path tag v1; git -C path push -q origin v1
cp "$here/solution/Jenkinsfile" template/; send template "Name the version of the path"
cp "$here/solution/Jenkinsfile" "$t/library/"; send "$t/library" "Name the version of the path"
say SUCCESS "$(built library 4)" "with version v1"; live library 1.4
sed -i 's/^    gitleaks git/    gitleeks git/' path/resources/path.sh; send path "The same mistake again"
echo "" >> "$t/library/README.md"; send "$t/library" "Another comma"; say SUCCESS "$(built library 5)" "a mistake on main no longer hurts"; live library 1.5
cp "$t/good" path/resources/path.sh; send path "Repair again"
./new-service clubs --owner clubs-team --about "Clubs and their meetings after school" >/dev/null || stop "clubs"; live clubs 1.1
expect 10 "correct answer"; expect 0 "another learner's work" someone-else
# the guard rails
sed -i 's/^replicas: 2/replicas: 50/' "$t/library/service.yaml"; send "$t/library" "Fifty copies"; built library 6 >/dev/null; SECONDS=0
for _ in {1..60}; do kubectl -n argocd annotate application service-library argocd.argoproj.io/refresh=normal --overwrite >/dev/null; sleep 2; kubectl -n argocd get application service-library -o jsonpath='{.status.conditions[*].message}' > "$t/rail"; [ -s "$t/rail" ] && break; sleep 4; done
grep -oE "replicas.{0,60}" "$t/rail" | head -2 | grep . || { echo "WRONG the guard rail said nothing"; bad=1; }; echo "      after $SECONDS s"; [ -z "${OUT:-}" ] || cp "$t/rail" "$OUT/rail.txt"
say 1.5 "$(version library)" "fifty copies are refused, and the old version goes on"
sed -i 's/^replicas: 50/replicas: 3/' "$t/library/service.yaml"; send "$t/library" "Three copies"; live library 1.7
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep "devops\|ci-"
if [ -n "${THEN:-}" ]; then
  # shellcheck source=/dev/null
  . "$THEN"; fi
finish
