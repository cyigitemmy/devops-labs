#!/usr/bin/env bash
# Laboratory 6.2: creates the project folder, its settings and your token.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-register}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
mkdir -p "$dir/src/register_report" "$dir/tests"
touch "$dir/src/register_report/__init__.py"
ask() { PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$here" python3 -c "import api, sys; print(api.$1(sys.argv[1]))" "$user"; }
code=$(ask code_for)
cat > "$dir/settings.yaml" <<S
# Settings for register-report. No passwords here.
register: $code
url: http://127.0.0.1:8600
timeout: 5          # seconds to wait for an answer
max_age_days: 7     # a backup may be this old
S
( umask 077; echo "export REGISTER_TOKEN=$(ask token_for)" > "$dir/.env" )
printf '.env\n.venv/\n__pycache__/\n*.egg-info/\n.pytest_cache/\nreport.json\n' > "$dir/.gitignore"
echo "Your project is in $dir. Your register is $code."
