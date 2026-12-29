#!/usr/bin/env bash
# Laboratory 8.1: copies the Fees Desk source code and writes your settings.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-fees-desk}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }

number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
password=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')

cp -r "$here/../fees-desk" "$dir"
printf 'SCHOOL_CODE=%s\nDB_PASSWORD=%s\n' "$code" "$password" > "$dir/.env"
chmod 600 "$dir/.env"
printf '.env\n' > "$dir/.gitignore"
echo "Source code ready in $dir. Your school code is $code."
