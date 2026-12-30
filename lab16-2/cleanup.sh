#!/usr/bin/env bash
# Laboratory 16.2: shows what belongs to you, asks, and removes only that.
# Run it in the folder backup. Usage: ./cleanup.sh <username>
set -uo pipefail
user=${1:?Usage: ./cleanup.sh <username>}
here=$(cd "$(dirname "$0")" && pwd); export AWS_PAGER=""
[ -x .venv/bin/python ] || { echo "Run this in the folder backup."; exit 2; }
mine=("Name=tag:Lab,Values=16.2" "Name=tag:Owner,Values=$user")
read -ra servers < <(aws ec2 describe-instances --filters "${mine[@]}" \
  "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' --output text)
read -ra snapshots < <(aws ec2 describe-snapshots --owner-ids self --filters "${mine[@]}" \
  --query 'Snapshots[].SnapshotId' --output text)
disks() { aws ec2 describe-volumes --filters "${mine[@]}" --query 'Volumes[].VolumeId' --output text; }
echo "Servers:   ${servers[*]}"; echo "Disks:     $(disks | xargs)"; echo "Snapshots: ${snapshots[*]}"
read -r -p "Delete all of this? Type yes: " answer
[ "$answer" = yes ] || { echo "Nothing is deleted."; exit 1; }
if [ ${#servers[@]} -gt 0 ]; then
  aws ec2 terminate-instances --instance-ids "${servers[@]}" >/dev/null
  aws ec2 wait instance-terminated --instance-ids "${servers[@]}"
fi
for disk in $(disks); do aws ec2 delete-volume --volume-id "$disk"; done
for snapshot in "${snapshots[@]}"; do aws ec2 delete-snapshot --snapshot-id "$snapshot"; done
exec "$here/check.sh" "$user" clean
