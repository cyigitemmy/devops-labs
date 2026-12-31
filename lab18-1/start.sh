#!/usr/bin/env bash
# Laboratory 18.1: brings the guards, a key for signatures, and two branches of
# colleagues. Run it in the folder ci of Chapter 9. Usage: ../../lab18-1/start.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ -d fees-desk/.git ] || {
  echo "Run this in the folder ci. If you have none: platform.sh"; exit 1; }
[ ! -e signing.yaml ] || { echo "This was done already."; exit 1; }
[ -z "$(git -C fees-desk status --porcelain)" ] || { echo "First commit your work in fees-desk."; exit 1; }
cp "$here/start/signing.yaml" .

# 1. The key pair. The public half goes into the project, the private half to Jenkins
openssl rand -hex 16 | tr -d '\n' > secrets/cosign_password
docker run --rm --user "$(id -u):$(id -g)" --volume "$PWD/secrets:/keys" --workdir /keys \
  --env COSIGN_PASSWORD="$(cat secrets/cosign_password)" \
  ghcr.io/sigstore/cosign/cosign:v3.1.7 generate-key-pair 2>/dev/null
mv secrets/cosign.key secrets/cosign_key; mv secrets/cosign.pub fees-desk/
chmod 644 secrets/cosign_key secrets/cosign_password

# 2. Two colleagues have been busy. (The secret is made here, by chance. It opens nothing.)
cd fees-desk; git switch -q main
commit() { git add -A; git -c user.name="$1" -c user.email="$1@example.com" commit -q -m "$2"; }
mv cosign.pub ../cosign.pub
git switch -q -c reminder
printf '"""Reminds parents by SMS."""\n\nSMS_KEY = "SK%s"\n\n\ndef text(name, amount):\n    return f"Dear parent of {name}: {amount} is still open."\n' \
  "$(openssl rand -hex 16)" > worker/reminder.py
commit bayo "Remind parents by SMS"
git switch -q main; git switch -q -c classes
echo 'PyYAML==5.3.1' >> worker/requirements.txt
printf '"""Reads the list of classes."""\nimport yaml\n\n\ndef classes(file):\n    return yaml.safe_load(file)["classes"]\n' > worker/classes.py
commit chika "Read the classes from a file"
# 3. Your own branch, with the guards
git switch -q main; git switch -q -c guards
mv ../cosign.pub .; mkdir -p scripts .githooks
cp "$here/start/scripts/guard.sh" scripts/; cp "$here/start/githooks/pre-commit" .githooks/
chmod +x scripts/guard.sh .githooks/pre-commit
echo "Three branches are in fees-desk: guards (yours), reminder and classes."
