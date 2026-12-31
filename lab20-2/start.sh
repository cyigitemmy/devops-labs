#!/usr/bin/env bash
# Laboratory 20.2: collects everything that you have built since Chapter 5, in one folder:
# master. If you still have the folder company of Laboratory 20.1, your own path is taken,
# otherwise the model answer. Usage, in your work folder: ../lab20-2/start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd); labs=$(cd "$here/.." && pwd); l() { echo "$labs/lab$1/solution/$2"; }
[ ! -e master ] || { echo "The folder master exists already."; exit 1; }
code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
mkdir master
# 1. The path for new services (Laboratory 20.1)
if [ -d company/path ] && ! grep -q TODO company/path/resources/path.sh company/new-service; then
  cp -r company/path company/template company/new-service master/; rm -rf master/{path,template}/.git
  mkdir -p master/gitops/argocd/apps; cp company/gitops/argocd/apps/catalog.yaml master/gitops/argocd/apps/
  echo "Taken from your folder company: path, template, new-service, catalog"
else
  cp -r "$labs"/lab20-1/start/{path,template} "$(l 20-1 new-service)" master/
  cp "$(l 20-1 path.sh)" master/path/resources/; cp "$(l 20-1 Jenkinsfile)" master/template/
  mkdir -p master/gitops/argocd/apps; cp "$(l 20-1 catalog.yaml)" master/gitops/argocd/apps/
  sed -i "s/USERNAME/$user/" master/path/resources/path.sh master/gitops/argocd/apps/catalog.yaml
  echo "Taken from the model answer: path, template, new-service, catalog"; fi
cd master
# 2. Fees Desk with its pipeline (9.2), its web server (11.2), its measurements (17.2) and its guards (18.1)
cp -r "$labs/fees-desk" "$labs/lab08-2/solution/." . 2>/dev/null; mkdir -p fees-desk
for part in api web worker; do cp -r "$part/." fees-desk/$part/; rm -r "${part:?}"; done
mv compose.yaml fees-desk/; find . -maxdepth 1 -name '.env*' -exec mv {} fees-desk/ \;
cp -r "$labs/lab09-1/app/." "$labs/lab09-2/app/." "$labs/lab11-2/app/web" \
  "$labs/lab17-2/app/." fees-desk/
cp "$(l 17-2 worker.py)" fees-desk/worker/
cp "$(l 18-1 guard.sh)" "$(l 18-1 release.sh)" fees-desk/scripts/
sed "s/SCH-0000/$code/" "$(l 18-1 Jenkinsfile)" > fees-desk/Jenkinsfile
sed -i 's/42\.7\.7/42.7.15/' fees-desk/api/pom.xml; echo 2.0 > fees-desk/VERSION
# 3. What Git says about production: pool (19.1), backup (19.2), measurements (17, 19.1)
mkdir -p gitops/{platform,values,chart/templates,monitoring}
cp "$(l 19-1 db-pool.yaml)" "$(l 17-1 queue-watch.yaml)" gitops/values/
cp "$(l 17-2 deployment.yaml)" gitops/chart/templates/
cp "$(l 19-1 network-pool.yaml)" "$(l 19-2 backup.yaml)" "$(l 17-1 network-monitoring.yaml)" gitops/platform/
cp "$(l 17-1 monitor-queue.yaml)" "$(l 17-2 monitor-app.yaml)" "$(l 17-2 probe.yaml)" \
  "$(l 17-2 rules.yaml)" "$(l 19-1 slo.yaml)" gitops/monitoring/
# 4. The monitoring stack, the way back, and your papers
mkdir monitoring; cp "$(l 17-1 values.yaml)" "$labs/lab17-1/start/dashboard.py" "$(l 17-1 panels.toml)" \
  "$(l 17-2 panels-service.toml)" "$labs"/lab17-2/start/{mail,page-watch}.yaml monitoring/
cp "$(l 17-2 alertmanager.yaml)" monitoring/values-alerts.yaml
mkdir recovery; cp "$(l 19-2 restore.sh)" recovery/
cp -r "$here/start/." .; mkdir -p surprises; chmod +x up.sh new-service recovery/*.sh
echo "Ready in the folder master: $(echo *)"
