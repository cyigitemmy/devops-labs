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
# TODO: send path and template, and give the path its tag v1. Bring new-service.

step "3. The monitoring"
# TODO: lab17-1/stack.sh reads the folder monitoring. The mailbox and the watcher.
#       This must come BEFORE step 4. Why?

step "4. What Git says about production"
# TODO: the applications of Fees Desk get two more: db-pool and queue-watch.
#       A new Application for the folder monitoring.
#       The API uses the pool. The namespace fees takes only signed images.

step "5. The store for the backups"
# TODO: lab19-2/store.sh and image.sh. Is there a backup from before? Bring it back.

step "6. Fees Desk goes through its own pipeline"
# TODO: the repository fees-desk, the pipeline (lab09-2/solution/job.sh), and wait until
#       the first signed release is in production.

step "7. The first service of another team"
# TODO: new-service, and wait until it answers.

cat > "$master/rebuild.toml" <<T
begin = $begin
end = $(date +%s)
T
step "Everything is there."
