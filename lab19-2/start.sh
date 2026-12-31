#!/usr/bin/env bash
# Laboratory 19.2: starts the store for the backups, builds the image, and puts your
# files into the folder gitops: platform/backup.yaml and recovery/.
# Run it in the folder gitops. Usage: ./start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -f argocd/root.yaml ] || { echo "Run this in the folder gitops of Laboratory 18.2."; exit 1; }
[ ! -e recovery ] || { echo "The folder recovery exists already."; exit 1; }
"$here/store.sh" up; "$here/image.sh"; "$here/store.sh" key
mkdir recovery; cp "$here"/start/{goals.toml,restore.sh,fire.sh} recovery/
cp "$here/start/backup.yaml" platform/; chmod +x recovery/*.sh
echo "New: platform/backup.yaml and the folder recovery. Commit them."
