#!/usr/bin/env bash
# Author's test of Laboratory 16.1 in the training cloud. Needs Docker, the AWS CLI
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
  "${@:4}" >"$t/answer" 2>&1; local code=$?
  if [ $code = "$1" ] && grep -qF -- "$2" "$t/answer"; then echo "ok    $3: $2"; keep "$t/answer" "${3// /-}.txt"
  else echo "WRONG $3: code $code, no '$2'"; tail -20 "$t/answer"; bad=1; fi; }
change() { sed -i "$1" waste.py; expect "$2" "$3"; cp "$here/solution/waste.py" .; }

"$labs/lab10-1/training-cloud.sh" start >/dev/null || exit 1
cd "$t" || exit 1; "$here/start.sh" $u || { echo "WRONG start.sh"; bad=1; finish; }
cd waste || exit 1
# shellcheck source=/dev/null
. .venv/bin/activate; both=(eu-north-1 eu-west-1); as=$labs/lab10-1/as.sh
later=$(date -u -d "+60 days" +%F)
says 1 "3 failed, 3 passed" "tests at the start" python -m pytest -q
expect 0 "nothing written"
cp "$here/solution/waste.py" .
says 0 "6 passed" "tests" python -m pytest -q
expect 8 "no role, no test of my own"
cp "$here/solution/test_waste.py" .
says 0 "7 passed" "seven tests" python -m pytest -q
says 0 "for 6 things" "today" python waste.py "${both[@]}"
says 0 "USD in a month, for 23 things" "later" python waste.py "${both[@]}" --now "$later"
says 0 '"usd_per_month"' "json" python waste.py eu-west-1 --now "$later" --json
says 1 "USD in a month" "too much" python waste.py "${both[@]}" --now "$later" --max 50
expect 9 "no role"
aws iam create-role --role-name waste-reader --assume-role-policy-document file://trust.json >/dev/null
aws iam put-role-policy --role-name waste-reader --policy-name waste-reader --policy-document file://reader.json
says 2 "DescribeSnapshots" "a right is missing" "$as" waste-reader python waste.py "${both[@]}" --now "$later"
# the planted fault: a tool that hides its errors
cp waste.py good.py; sed -i 's/^        print(f"waste: {error}", file=sys.stderr)/        found = []/; /^        return 2$/d' waste.py
says 0 "0.00 USD in a month, for 0 things" "the hidden error" "$as" waste-reader python waste.py "${both[@]}" --now "$later"
expect 8 "a tool that hides its errors"
cp good.py waste.py; rm good.py
aws iam put-role-policy --role-name waste-reader --policy-name waste-reader --policy-document "file://$here/solution/reader.json"
says 0 "for 23 things" "the role" "$as" waste-reader python waste.py "${both[@]}" --now "$later"
says 254 "not authorized" "the role changes nothing" "$as" waste-reader aws ec2 allocate-address
expect 10 "correct answer"; expect 10 "a second time"
says 0 "all pages:    1200" "all pages" python "$here/examples/pages.py"
says 1 "offset-naive" "the practice program" python "$here/practice/broken.py"
expect 0 "another learner's account" someone-else
change 's/tag(thing, "Keep") != "yes"/True/' 7 "Keep is not read"
change 's/tag(thing, "Keep") != "yes"/not tag(thing, "Keep")/' 8 "Keep=no is not read"
change 's/ and volume\["CreateTime"\] < limit//' 8 "young disks"
change 's/and snapshot\["SnapshotId"\] not in used_by_images/and True/' 7 "the snapshot of an image"
change 's/volume\["Size"\] \* PRICES/PRICES/' 8 "wrong prices"
change 's/PRICES\["address"\])/0) if 0 else None/' 8 "no addresses"
aws iam put-role-policy --role-name waste-reader --policy-name waste-reader \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"ec2:*","Resource":"*"}]}'
expect 9 "a role with too many rights"
finish
