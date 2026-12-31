#!/usr/bin/env bash
# Laboratory 17.1: brings Fees Desk 1.3.2 into the cluster "devops", as you did it in
# Laboratory 13.1, if you no longer have it. It makes the folder prod.
# Usage: ./app.sh <username>
set -euo pipefail
user=${1:?Usage: ./app.sh <username>}
labs=$(cd "$(dirname "$0")/.." && pwd)
[ ! -e prod ] || { echo "The folder prod exists already. Move it away, or use your own cluster."; exit 1; }
"$labs/lab12-1/cluster.sh" up
"$labs/lab12-1/images.sh" "$user"
"$labs/lab13-1/start.sh" "$user"; cd prod
cp "$labs"/lab13-1/solution/chart/templates/* chart/templates/
cp "$labs"/lab13-1/solution/{rights,network}.yaml .
sed -i 's/1\.3\.0/1.3.2/' values/{web,api,worker}.yaml
kubectl config set-context --current --namespace=fees >/dev/null
kubectl apply -f namespace.yaml >/dev/null
kubectl create secret generic fees-db --from-literal=DB_PASSWORD="$(openssl rand -hex 12)" >/dev/null
kubectl apply -f config.yaml -f db.yaml -f rights.yaml -f network.yaml >/dev/null
kubectl rollout status statefulset/db --timeout=300s
for name in queue api worker web; do
  helm upgrade --install $name chart -f values/$name.yaml --wait --timeout 5m >/dev/null; done
helm list
