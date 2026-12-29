#!/usr/bin/env bash
# Laboratory 2.1: creates the files of a school portal, and an empty answer sheet.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-evidence}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
python3 "$here/make.py" "$user" "$dir"
cat > "$dir/answers.txt" <<'A'
requests=
busiest_address=
worst_hour=
bytes_sent=
server_errors=
largest_file=
open_file=
A
echo "The evidence is in the folder $dir."
