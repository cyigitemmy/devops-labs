#!/usr/bin/env bash
# Laboratory 19.1: builds the state at the end of Laboratory 17.2, if you no longer have
# it: the cluster, Fees Desk 1.4.0, its measurements and its alerts. It makes the
# folder prod. Usage: ./platform.sh <username>
set -euo pipefail
user=${1:?Usage: ./platform.sh <username>}
labs=$(cd "$(dirname "$0")/.." && pwd); a=$labs/lab17-1; b=$labs/lab17-2
"$a/app.sh" "$user"; cd prod
"$a/start.sh" "$user"; "$b/start.sh"
cp "$a/solution/values.yaml" "$a/solution/panels.toml" "$b/solution/panels-service.toml" monitoring/
cp "$b/solution/alertmanager.yaml" monitoring/values-alerts.yaml
"$a/stack.sh"
cp "$b/solution/worker.py" .; "$b/images.sh" "$user"
cp "$b/solution/deployment.yaml" chart/templates/; sed -i '/^port: 0/i metricsPort: 0           # a port that only shows measurements' chart/values.yaml
sed -i 's/1\.3\.2/1.4.0/' values/{api,worker}.yaml; echo "metricsPort: 9100" >> values/worker.yaml
for name in api worker; do
  helm upgrade $name chart -f values/$name.yaml --wait --timeout 5m >/dev/null; done
cp "$a/solution/queue-watch.yaml" values/
helm upgrade --install queue-watch chart -f values/queue-watch.yaml --wait --timeout 5m >/dev/null
kubectl apply -f monitoring/mail.yaml -f monitoring/page-watch.yaml -f monitoring/logs.yaml \
  -f "$a/solution/monitor-queue.yaml" -f "$a/solution/network-monitoring.yaml" \
  -f "$b/solution/monitor-app.yaml" -f "$b/solution/probe.yaml" -f "$b/solution/rules.yaml"
for board in panels panels-service; do
  python3 monitoring/dashboard.py monitoring/$board.toml | kubectl apply -f -; done
echo "Ready in the folder prod."
