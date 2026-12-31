#!/usr/bin/env bash
# Laboratory 20.1: one platform out of the parts that you know. Jenkins, Gitea and the agent
# (Chapter 9), the cluster with Argo CD and Kyverno (Chapter 18), and one key for all
# signatures. It makes the folder company. Usage: ./platform.sh up <username> | down
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$(cd "$here/.." && pwd)
export GITOPS_KEYS=${GITOPS_KEYS:-$HOME/.gitops-lab} no_proxy="gitea,jenkins,127.0.0.1,localhost${no_proxy:+,$no_proxy}"
keys=$GITOPS_KEYS; api=http://gitea:3000/api/v1
say() { echo "$(date +%T)  $*"; }
ask() { curl -fsS -o /dev/null -u "$user:$(cat "$keys/owner")" -H 'Content-Type: application/json' "$@"; }

make_keys() {  # certificates, passwords, and one pair of keys for signatures
  mkdir -p "$keys"; chmod 700 "$keys"
  (cd "$keys"
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
      -subj "/CN=Practice CA" -keyout ca.key -out ca.crt
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
      -subj "/CN=registry.local" -keyout tls.key -out tls.csr
    openssl x509 -req -in tls.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 \
      -extfile <(echo "subjectAltName=DNS:registry.local") -out tls.crt) 2>/dev/null
  chmod 644 "$keys/tls.key"; openssl rand -hex 12 | tr -d '\n' > "$keys/reader"
  openssl rand -hex 16 | tr -d '\n' > "$keys/cosign_password"
  docker run --rm --user "$(id -u):$(id -g)" --volume "$keys:/keys" --workdir /keys \
    --env COSIGN_PASSWORD="$(cat "$keys/cosign_password")" \
    ghcr.io/sigstore/cosign/cosign:v3.1.7 generate-key-pair 2>/dev/null; }

factory() {  # Jenkins, Gitea and the agent
  "$labs/lab09-1/start.sh" "$user" >/dev/null; cd ci
  "$labs/lab09-1/solution/agent.sh"
  cp secrets/admin_password "$keys/owner"
  cp "$keys/cosign.key" secrets/cosign_key; cp "$keys/cosign_password" secrets/
  chmod 644 secrets/cosign_key secrets/cosign_password
  cp "$labs/lab18-1/start/signing.yaml" .; "$labs/lab18-1/solution/configure.sh"
  cat "$labs/lab09-2/solution/gitea-server.yaml" "$here/start/library.yaml" >> jenkins/jenkins.yaml
  [ -z "${JENKINS_IMAGE:-}" ] || printf 'FROM %s\nCOPY jenkins.yaml /usr/share/jenkins/jenkins.yaml\n' \
    "$JENKINS_IMAGE" > jenkins/Dockerfile
  docker compose -f compose.yaml -f signing.yaml up -d --build --quiet-pull >"$keys/log" 2>&1 ||
    { tail "$keys/log"; exit 1; }
  "$labs/lab09-1/gitea-setup.sh" "$user" >/dev/null
  docker compose exec -T gitea gitea admin user create --username argocd --password "$(cat "$keys/reader")" \
    --email argocd@example.com --must-change-password=false >/dev/null
  for _ in {1..80}; do curl -fsS -u "admin:$(cat "$keys/owner")" \
    'http://jenkins:8088/computer/lab-vm/api/json?tree=offline' 2>/dev/null |
    grep -q '"offline":false' && break; sleep 3; done
  # One folder in Jenkins, which looks for itself what is new in the organisation services
  jar=$(mktemp); jenkins() { curl -fsS -o /dev/null -b "$jar" -c "$jar" -u "admin:$(cat "$keys/owner")" "$@"; }
  crumb=$(curl -fsS -b "$jar" -c "$jar" -u "admin:$(cat "$keys/owner")" http://jenkins:8088/crumbIssuer/api/json |
    sed 's/.*"crumb":"\([^"]*\)".*/\1/')
  jenkins -H "Jenkins-Crumb: $crumb" -H 'Content-Type: application/xml' \
    --data-binary @"$here/start/services-folder.xml" 'http://jenkins:8088/createItem?name=services'
  rm -f "$jar"; cd ..; }

git_server() {  # two organisations: the platform team, and the services of everybody
  echo "http://$user:$(cat "$keys/owner")@gitea%3a3000" > "$keys/git"; chmod 600 "$keys/git"
  for name in platform services; do ask "$api/orgs" -d "{\"username\": \"$name\", \"visibility\": \"private\"}"; done
  units='["repo.code", "repo.pulls", "repo.issues", "repo.releases"]'
  team() {  # team <organisation> <permission>: robot becomes a member
    id=$(curl -fsS -u "$user:$(cat "$keys/owner")" -H 'Content-Type: application/json' "$api/orgs/$1/teams" \
      -d "{\"name\": \"robots\", \"permission\": \"$2\", \"includes_all_repositories\": true, \"units\": $units}" |
      python3 -c 'import json, sys; print(json.load(sys.stdin)["id"])')
    ask -X PUT "$api/teams/$id/members/robot"; }
  team platform read; team services write
  # Gitea tells Jenkins about each new service, and each push
  ask "$api/orgs/services/hooks" -d '{"type": "gitea", "active": true,
    "events": ["create", "delete", "push", "pull_request", "repository"],
    "config": {"url": "http://jenkins:8088/gitea-webhook/post", "content_type": "json"}}'
  ask "$api/user/repos" -d '{"name": "fees-prod", "private": true, "default_branch": "main"}'
  ask -X PUT "$api/repos/$user/fees-prod/collaborators/argocd" -d '{"permission": "read"}'
  ask -X PUT "$api/repos/$user/fees-prod/collaborators/robot" -d '{"permission": "write"}'
  for name in path template; do
    ask "$api/orgs/platform/repos" -d "{\"name\": \"$name\", \"private\": true, \"default_branch\": \"main\"}"; done; }

repository() {  # repository <folder> <owner/name> <message>: the first commit
  (cd "$1"; git init -q -b main; git config user.name "$user"; git config user.email "$user@example.com"
    git config credential.helper "store --file $keys/git"
    git remote add origin "http://gitea:3000/$2.git"
    git add -A; git commit -q -m "$3"; git push -q -u origin main); }

production() {  # the folder gitops: Fees Desk as in Chapter 18, and room for new services
  code=$(printf 'SCH-%04d' $(($(printf '%s' "$user" | cksum | cut -d' ' -f1) % 10000)))
  mkdir -p gitops/platform gitops/services; touch gitops/services/.keep
  cp -r "$labs/lab18-2/start/argocd" "$here/start/gitops/service" gitops/
  cp "$labs"/lab13-1/start/{namespace,config,db}.yaml "$labs/lab13-1/solution/network.yaml" gitops/platform/
  cp -r "$labs/lab13-1/start/chart" "$labs/lab13-1/start/values" gitops/
  cp "$labs"/lab13-1/solution/chart/templates/* gitops/chart/templates/
  cp "$labs"/lab18-2/solution/apps/{platform,services}.yaml gitops/argocd/apps/
  mv gitops/argocd/apps/services.yaml gitops/argocd/apps/fees-desk.yaml
  sed -i 's/name: services, namespace: argocd/name: fees-desk, namespace: argocd/' gitops/argocd/apps/fees-desk.yaml
  sed -i "s/SCH-0000/$code/; s/^metadata:$/metadata:\n  namespace: fees/" gitops/platform/config.yaml
  sed -i "s/^  name: db$/  name: db\n  namespace: fees/" gitops/platform/db.yaml
  sed -i "s#localhost:5000/#registry.local/#" gitops/values/*.yaml gitops/chart/values.yaml
  sed -i 's/1\.3\.0/1.3.2/' gitops/values/{web,api,worker}.yaml
  sed -i "s/USERNAME/$user/" gitops/argocd/*.yaml gitops/argocd/apps/*.yaml
  cp "$here/start/gitops/namespace-services.yaml" gitops/platform/
  # Only signed images may start in the namespace services
  python3 - "$labs/lab18-2/start/later/only-signed.yaml" "$keys/cosign.pub" > gitops/platform/only-signed.yaml <<'P'
import re, sys
text, key = open(sys.argv[1]).read(), open(sys.argv[2]).read().split("\n")
text = re.sub(r" {12}-----BEGIN.*?END PUBLIC KEY-----\n",
              "".join(" " * 12 + line + "\n" for line in key if line), text, flags=re.S)
text = text.replace("# In the namespace fees, an", "# In each namespace with the label images=signed, an")
print(text.replace("matchLabels: { kubernetes.io/metadata.name: fees }", "matchLabels: { images: signed }"), end="")
P
  repository gitops "$user/fees-prod" "Fees Desk 1.3.2, and room for new services"
  cp -r "$here/start/path" "$here/start/template" .
  sed -i "s/USERNAME/$user/" path/resources/path.sh
  repository path platform/path "The path, as we found it"
  repository template platform/template "An empty service"; }

case ${1:-} in
  up) user=${2:?Usage: ./platform.sh up <username>}
    [ ! -e company ] || { echo "The folder company exists already."; exit 1; }
    [ ! -e "$keys/owner" ] || { echo "$keys exists. Remove the old platform first: platform.sh down"; exit 1; }
    mkdir company; cd company
    say "keys"; make_keys
    say "Jenkins and Gitea"; factory
    say "repositories"; git_server; production
    say "images of Fees Desk"; "$labs/lab12-1/images.sh" "$user" >/dev/null
    say "cluster"; "$labs/lab18-2/platform.sh" cluster >"$keys/log" 2>&1 || { tail "$keys/log"; exit 1; }
    docker network connect --alias git.local kind ci-gitea-1
    say "Argo CD and Kyverno"; (cd gitops; "$labs/lab18-2/bootstrap.sh" >/dev/null
      kubectl --context kind-devops apply -f argocd/root.yaml >/dev/null)
    cp "$here/start/new-service" .; chmod +x new-service
    sed "s/USERNAME/$user/" "$here/start/catalog.yaml" > catalog.yaml
    say "Ready in the folder company: $(echo *)" ;;
  down)
    # The two passwords of the backup store must survive. Without them, no backup can be read
    kept=$(mktemp -d); mv "$keys"/{backup,store}_password "$kept/" 2>/dev/null || true
    "$labs/lab18-2/platform.sh" down >/dev/null 2>&1 || true
    if [ -n "$(ls "$kept")" ]; then mkdir -p "$keys"; chmod 700 "$keys"; mv "$kept"/* "$keys/"; fi
    docker compose --project-name ci down --volumes >/dev/null 2>&1 || true
    echo "The platform is gone. You may now delete the folder company." ;;
  *) echo "Usage: ./platform.sh up <username> | down"; exit 1 ;;
esac
