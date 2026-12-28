#!/usr/bin/env bash
# Laboratory 1.2: creates your deployment log and an empty answer sheet.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-delivery}
here=$(cd "$(dirname "$0")" && pwd)
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
mkdir -p "$dir"
"$here/log.sh" "$user" > "$dir/deployments.csv"
cat > "$dir/answers.txt" <<'A'
change_lead_time_hours=
deployments_per_week=
recovery_time_minutes=
change_fail_percent=
rework_percent=
A
echo "Your log and an empty answer sheet are in the folder $dir."
