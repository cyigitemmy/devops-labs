#!/usr/bin/env bash
# Laboratory 5.2: creates a repository with two branches that will conflict.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-fees-lab}
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }

# Each learner gets a different late fee, worked out from the username.
fee=$(( 1000 + $(printf '%s' "$user" | cksum | cut -d' ' -f1) % 900 ))

git init -q -b main "$dir"
cd "$dir"
save() { git add -A
         git -c user.name="Lab Setup" -c user.email=setup@example.com \
             commit -q -m "$1"; }

printf 'currency=NGN\ntuition=85000\nlate_fee=0\ngrace_days=0\n' > fees.conf
save "Add fee settings"

git switch -q -c feature/late-fee
sed -i "s/^late_fee=.*/late_fee=$fee/" fees.conf
save "Set the late fee"

git switch -q main
sed -i 's/^grace_days=.*/grace_days=14/' fees.conf
save "Allow 14 days of grace"

echo "Repository ready in $dir. Your late fee is NGN $fee."
