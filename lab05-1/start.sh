#!/usr/bin/env bash
# Laboratory 5.1: creates a folder for your portfolio, and copies your earlier
# work into it. It also adds two files that must NOT be published.
# Run it in your "work" folder.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-devops-portfolio}
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
mkdir -p "$dir"
cat > "$dir/README.md" <<R
# DevOps portfolio

Work from *DevOps Engineering: A Self-Paced Path from Beginner to Master*.

Learner code: PF-$(printf '%04d' $((number % 10000)))
R
copied=0
for file in delivery/answers.txt delivery/advice.txt evidence/answers.txt \
            network/plan.csv monitor/monitor.sh deploy/deploy.sh; do
  if [ -f "$file" ]; then
    mkdir -p "$dir/$(dirname "$file")"; cp -p "$file" "$dir/$file"
    copied=$((copied + 1))
  fi
done
echo "PORTFOLIO_TOKEN=pf_$(printf '%s' "token $user" | sha256sum | cut -c1-24)" > "$dir/.env"
echo "2026-12-29 10:00:00 debugging message" > "$dir/monitor.log"
echo "Your portfolio is in $dir. It holds $copied earlier files."
echo "Never publish .env (a pretend password) or monitor.log."
