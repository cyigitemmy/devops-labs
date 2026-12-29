#!/usr/bin/env bash
# Laboratory 6.1: creates a project folder with your own web server log.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-loganalyser}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
mkdir -p "$dir/tests"
python3 "$here/make_log.py" "$user" > "$dir/access.log"
cat > "$dir/sample.log" <<'L'
10.0.0.1 - - [29/Dec/2026:08:10:00 +0100] "GET /fees?id=7 HTTP/1.1" 200 512
10.0.0.2 - - [29/Dec/2026:08:20:00 +0100] "GET /fees HTTP/1.1" 200 498
10.0.0.1 - - [29/Dec/2026:08:30:00 +0100] "GET / HTTP/1.1" 304 0
this line is damaged
10.0.0.3 - - [29/Dec/2026:09:00:00 +0100] "GET /results HTTP/1.1" 500 87
L
printf '.venv/\n__pycache__/\n.pytest_cache/\n' > "$dir/.gitignore"
echo "pytest==9.2.0" > "$dir/requirements-dev.txt"
echo "Your project is in $dir. access.log has $(wc -l < "$dir/access.log") lines."
