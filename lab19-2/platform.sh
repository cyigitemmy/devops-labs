#!/usr/bin/env bash
# Laboratory 19.2: builds Fees Desk 1.3.2, looked after by Argo CD, if you no longer have
# the cluster of Laboratory 18.2. It makes the folder gitops.
# Usage: ./platform.sh <username>
set -euo pipefail
user=${1:?Usage: ./platform.sh <username>}
labs=$(cd "$(dirname "$0")/.." && pwd)
"$labs/lab18-2/platform.sh" up "$user"; cd gitops
for file in platform services; do
  sed "s/USERNAME/$user/" "$labs/lab18-2/solution/apps/$file.yaml" > argocd/apps/$file.yaml; done
sed -i 's/1\.3\.0/1.3.2/' values/{web,api,worker}.yaml
git add -A; git commit -qm "Four services, version 1.3.2"; git push -q
"$labs/lab18-2/bootstrap.sh"; kubectl --context kind-devops apply -f argocd/root.yaml
until curl --noproxy '*' -fs -m 5 -o /dev/null http://127.0.0.1:8000/; do sleep 3; done
echo "Fees Desk is there: http://127.0.0.1:8000"
