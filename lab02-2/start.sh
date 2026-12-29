#!/usr/bin/env bash
# Laboratory 2.2: creates the files that you will install as a service.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-noticeboard}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
mkdir -p "$dir/notices"
cp "$here/app.py" "$dir/"
printf 'SCHOOL_CODE=SCH-%04d\nPORT=8090\n' $((number % 10000)) > "$dir/settings.env"
(umask 077; head -c 24 /dev/urandom | base64 > "$dir/staff-token")
cd "$dir/notices"
echo "Welcome to the new term. Classes begin on Monday at 8 a.m." > 1-welcome.txt
echo "The library is open until 6 p.m. on weekdays." > 2-library.txt
echo "The Noticeboard files are in the folder $dir."
