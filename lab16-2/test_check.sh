#!/usr/bin/env bash
# Author's test of Laboratory 16.2 in the training cloud. Needs Docker, the AWS CLI
# version 2, Python 3.11 or newer, the internet and the free port 4566.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; t=$(mktemp -d)
export HOME=$t AWS_PROFILE=training AWS_PAGER="" no_proxy=127.0.0.1,localhost
unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_REGION AWS_DEFAULT_REGION
finish() { "$labs/lab10-1/training-cloud.sh" stop >/dev/null; rm -rf "$t"; exit "$bad"; }
keep() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
expect() {  # expect <score> <description> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check-$1.txt"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
says() {  # says <exit code> <text> <description> <command>
  timeout 120 "${@:4}" >"$t/answer" 2>&1; local code=$?
  if [ $code = "$1" ] && grep -qF -- "$2" "$t/answer"; then echo "ok    $3: $2"; keep "$t/answer" "${3// /-}.txt"
  else echo "WRONG $3: code $code, no '$2'"; tail -20 "$t/answer"; bad=1; fi; }
newest() { aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Name,Values=$1" Name=tag:MadeBy,Values=backup.py \
  --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text; }

"$labs/lab10-1/training-cloud.sh" start >/dev/null || exit 1
cd "$t" || exit 1; "$here/start.sh" $u || { echo "WRONG start.sh"; bad=1; finish; }
cd backup || exit 1
# shellcheck source=/dev/null
. .venv/bin/activate
expect 0 "nothing done"
says 0 "hours old" "the first list" python backup.py list
says 1 "NO FRESH BACKUP of fees-db" "too old" python backup.py list --max-age 0
says 1 "3 failed, 2 passed" "tests at the start" python -m pytest -q
says 0 "2 snapshot(s) complete." "create" python backup.py create
expect 2 "only create"
cp "$here/solution/backup.py" .
says 0 "5 passed" "tests" python -m pytest -q
says 0 "4 snapshot(s). Nothing is deleted yet." "the plan" python backup.py clean
says 2 "--keep must be 1 or more" "keep nothing" python backup.py clean --keep 0
# the planted fault: a tool that no longer looks for its own tag
cp backup.py good.py; sed -i 's/OwnerIds=\["self"\], Filters=with_tags(MINE)))/OwnerIds=["self"]))/' backup.py
says 0 "of fees-db" "the plan without a filter" python backup.py clean
grep -c "^would delete" "$t/answer"; expect 4 "a tool without a filter"
cp good.py backup.py; rm good.py
says 0 "4 snapshot(s)." "clean" python backup.py clean --yes
says 0 "0 snapshot(s)." "clean again" python backup.py clean --yes
expect 6 "no restore, no test of my own"
says 2 "InvalidSnapshot.NotFound" "a wrong number" python backup.py restore snap-0123456789abcdef0
says 0 "is kept." "restore" python backup.py restore "$(newest fees-db)"
says 1 "NO FRESH BACKUP of fees-db" "the restored disk has no backup" python backup.py list
expect 8 "the new disk has no backup"
cp "$here/solution/test_backup.py" .; says 0 "6 passed" "six tests" python -m pytest -q
says 0 "2 snapshot(s) complete." "create again" python backup.py create
says 0 "1 snapshot(s)." "clean at the end" python backup.py clean --yes
says 0 "hours old" "the last list" python backup.py list
expect 10 "correct answer"; expect 10 "a second time"; expect 0 "another learner" someone-else
change() { sed -i "$1" backup.py; expect "$2" "$3"; cp "$here/solution/backup.py" .; }
change 's/, reverse=True//' 7 "the newest are deleted"
change 's/if options.yes:/if True:/' 8 "no dry run"
change 's/if snapshot\["State"\] == "completed"/if True/' 7 "a failed snapshot counts"
says 1 "no server uses the disk" "a second restore" python backup.py restore "$(aws ec2 describe-snapshots --owner-ids self \
  --filters Name=tag:Night,Values=4 Name=tag:Name,Values=fees-db --query 'Snapshots[0].SnapshotId' --output text)"
for _ in 1 2; do aws ec2 delete-snapshot --snapshot-id "$(newest fees-web)"; done; expect 8 "a backup is missing"
aws ec2 create-volume --availability-zone eu-north-1a --size 1 >/dev/null
echo no | "$here/cleanup.sh" $u >/dev/null 2>&1 && { echo "WRONG cleanup did not stop"; bad=1; }
says 0 "Nothing of $u is left." "clean up" bash -c "echo yes | '$here/cleanup.sh' $u"
[ "$(aws ec2 describe-volumes --filters Name=size,Values=1 --query 'length(Volumes)')" = 1 ] || { echo "WRONG cleanup deleted too much"; bad=1; }
finish
