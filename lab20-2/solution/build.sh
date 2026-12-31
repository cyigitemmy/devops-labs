#!/usr/bin/env bash
# The author's model answer for up.sh and for the change of Fees Desk's release.
# Run it in the folder master. Usage: build.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cp "$here/up.sh" .;  cp "$here/release.sh" fees-desk/scripts/; cp -r "$here/docs/." docs/
rm -f docs/decisions/0000-template.md
