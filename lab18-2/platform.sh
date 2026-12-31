#!/usr/bin/env bash
# Laboratory 18.2: the surroundings. A cluster, your registry behind a certificate,
# and a Git server that stands outside the cluster.
# Usage: ./platform.sh up <username> | cluster | down
#   up       everything, and the folder gitops with your repository
#   cluster  only a new, empty cluster. Git and the registry stay as they are
#   down     removes the cluster, the Git server and the registry with the certificate
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..
keys=${GITOPS_KEYS:-$HOME/.gitops-lab}          # the certificates and passwords
gitea=gitea/gitea:29.0.0-rootless
say() { echo "-- $*"; }

certificate() {  # a small authority of our own, and a certificate for registry.local
  [ ! -e "$keys/tls.crt" ] || return 0
  mkdir -p "$keys"; chmod 700 "$keys"
  (cd "$keys"
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
      -subj "/CN=Practice CA" -keyout ca.key -out ca.crt
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
      -subj "/CN=registry.local" -keyout tls.key -out tls.csr
    openssl x509 -req -in tls.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 \
      -extfile <(echo "subjectAltName=DNS:registry.local") -out tls.crt) 2>/dev/null
  chmod 644 "$keys/tls.key"
  for name in owner reader; do openssl rand -hex 12 | tr -d '\n' > "$keys/$name"; done; }

cluster() {
  kind get clusters 2>/dev/null | grep -qx devops && {
    echo "There is a cluster devops already. Remove it first: ~/devops-labs/lab12-1/cluster.sh down"; exit 1; }
  "$labs/lab12-1/cluster.sh" up
  # The same images as in localhost:5000, but behind a certificate
  docker rm -f registry-tls >/dev/null 2>&1 || true
  docker run -d --name registry-tls --network kind --network-alias registry.local \
    -v registry-data:/var/lib/registry:ro -v "$keys:/tls:ro" \
    -e REGISTRY_HTTP_ADDR=:443 -e REGISTRY_HTTP_TLS_CERTIFICATE=/tls/tls.crt \
    -e REGISTRY_HTTP_TLS_KEY=/tls/tls.key --user 0 registry:3 >/dev/null
  for node in $(kind get nodes --name devops); do     # each node trusts our authority
    dir=/etc/containerd/certs.d/registry.local
    docker exec "$node" mkdir -p $dir
    docker cp -q "$keys/ca.crt" "$node:$dir/ca.crt"
    printf '[host."https://registry.local"]\n  ca = "%s/ca.crt"\n' $dir |
      docker exec -i "$node" sh -c "cat > $dir/hosts.toml"; done
  docker network connect --alias git.local kind git 2>/dev/null || true
  kubectl config set-context --current --namespace=fees >/dev/null; }

git_server() {  # git_server <username>
  docker start git >/dev/null 2>&1 || docker run -d --name git -p 127.0.0.1:3001:3000 \
    -v git-data:/var/lib/gitea -e GITEA__security__INSTALL_LOCK=true \
    -e GITEA__server__ROOT_URL=http://127.0.0.1:3001/ -e GITEA__server__DISABLE_SSH=true \
    -e GITEA__service__DISABLE_REGISTRATION=true -e GITEA__actions__ENABLED=false $gitea >/dev/null
  for _ in {1..60}; do curl --noproxy '*' -fs -o /dev/null http://127.0.0.1:3001/api/healthz && break; sleep 2; done
  docker exec git gitea admin user create --username "$1" --password "$(cat "$keys/owner")" \
    --email "$1@example.com" --must-change-password=false --admin >/dev/null
  docker exec git gitea admin user create --username argocd --password "$(cat "$keys/reader")" \
    --email argocd@example.com --must-change-password=false >/dev/null
  api() { curl --noproxy '*' -fsS -o /dev/null -u "$1:$(cat "$keys/owner")" \
    -H 'Content-Type: application/json' "http://127.0.0.1:3001/api/v1/$2" "${@:3}"; }
  api "$1" user/repos -d '{"name": "fees-prod", "private": true, "default_branch": "main"}'
  # Argo CD may read this repository, and nothing more
  api "$1" "repos/$1/fees-prod/collaborators/argocd" -X PUT -d '{"permission": "read"}'; }

repository() {  # repository <username>: the folder gitops, as the first commit
  code=$(printf 'SCH-%04d' $(($(printf '%s' "$1" | cksum | cut -d' ' -f1) % 10000)))
  mkdir -p gitops/platform; cp -r "$here/start/." gitops/
  cp "$labs"/lab13-1/start/{namespace,config,db}.yaml "$labs/lab13-1/solution/network.yaml" gitops/platform/
  cp -r "$labs/lab13-1/start/chart" "$labs/lab13-1/start/values" gitops/
  cp "$labs"/lab13-1/solution/chart/templates/* gitops/chart/templates/
  sed -i "s/SCH-0000/$code/; s/^metadata:$/metadata:\n  namespace: fees/" gitops/platform/config.yaml
  sed -i "s/^  name: db$/  name: db\n  namespace: fees/" gitops/platform/db.yaml
  sed -i "s#localhost:5000/#registry.local/#" gitops/values/*.yaml gitops/chart/values.yaml
  sed -i "s/USERNAME/$1/" gitops/argocd/*.yaml gitops/argocd/apps/*.yaml
  cd gitops; git init -q -b main
  git config user.name "$1"; git config user.email "$1@example.com"
  git config credential.helper "store --file $keys/git"
  echo "http://$1:$(cat "$keys/owner")@127.0.0.1%3a3001" > "$keys/git"; chmod 600 "$keys/git"
  git remote add origin "http://127.0.0.1:3001/$1/fees-prod.git"
  git add -A; git commit -q -m "Fees Desk 1.3.0, as it was in Chapter 13"
  git push -q -u origin main
  echo "Ready in the folder gitops. Your school code is $code."; }

case ${1:-} in
  up) user=${2:?Usage: ./platform.sh up <username>}
    [ ! -e gitops ] || { echo "The folder gitops exists already."; exit 1; }
    say "certificate"; certificate
    say "images"; "$labs/lab12-1/images.sh" "$user"
    say "Git server"; git_server "$user"
    say "cluster"; cluster
    say "repository"; repository "$user" ;;
  cluster) cluster ;;
  down) "$labs/lab12-1/cluster.sh" down; docker rm -fv registry-tls git >/dev/null 2>&1 || true
    docker volume rm git-data >/dev/null 2>&1 || true; rm -rf "${keys:?}" ;;
  *) echo "Usage: ./platform.sh up <username> | cluster | down"; exit 1 ;;
esac
