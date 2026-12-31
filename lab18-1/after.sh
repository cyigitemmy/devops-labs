# The author's test of Laboratory 18.1. The test of Chapter 9 reads it after its part
# 9.2, so that Jenkins, Gitea and a released project are there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here18=$labs/lab18-1; echo "== 18.1"
[ -z "${TRIVY_SEED:-}" ] || { sudo mkdir -p /home/jenkins/.cache; sudo cp -r "$TRIVY_SEED/trivy" /home/jenkins/.cache/trivy; sudo chown -R jenkins: /home/jenkins/.cache; }
main() { wait_number job/fees/job/main "$1"; }
keeplog() { [ -z "${OUT:-}" ] || cp "$t/answer" "$OUT/$1"; }
says() { "${@:4}" >"$t/answer" 2>&1; local code=$?   # says <exit code> <text> <case> <command>
  if [ $code = "$1" ] && grep -qF -- "$2" "$t/answer"; then echo "ok    $3"; else echo "WRONG $3: code $code"; tail -15 "$t/answer"; bad=1; fi; }
now=$(last job/fees/job/main | cut -d' ' -f1)
check18() { local out got; out=$(cd ci && "$here18/check.sh" "${3:-$u}" 2>&1); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check18-1-$got.txt"
  if [ "${got:-none}" = "$1" ]; then echo "ok    18-1 $2: $got/10"; else echo "WRONG 18-1 $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
check18 0 "no guards"
(cd ci && "$here18/start.sh") || stop "start.sh"
(cd ci && "$here18/solution/configure.sh")
dc() { (cd "$t/ci" && docker compose -f compose.yaml -f signing.yaml "$@"); }
up
# the guards, on the own machine
in_project() { (cd ci/fees-desk && "$@"); }
cp "$here18/solution/guard.sh" "$here18/solution/release.sh" ci/fees-desk/scripts/
sed 's/SCH-0000/SCH-3559/' "$here18/solution/Jenkinsfile" > ci/fees-desk/Jenkinsfile
says 0 "no leaks found" "no secret in the history" in_project ./scripts/guard.sh secrets; keeplog secrets.txt
says 1 "CVE-2026-42198" "the scanner finds a real weakness in Fees Desk" in_project ./scripts/guard.sh libraries; keeplog libraries.txt
g config core.hooksPath .githooks
g add -A; echo "KEY = \"SK$(openssl rand -hex 16)\"" > ci/fees-desk/worker/oops.py; g add -A
says 1 "leaks found: 1" "the hook stops a commit with a secret" in_project git commit -qm "Oops"; g rm -q --cached worker/oops.py; rm ci/fees-desk/worker/oops.py
commit "The guards"; push guards; n=$(request guards)
say FAILURE "$(wait_number "job/fees/job/PR-$n" 1)" "the guards stop their own request: the old driver"
sed -i 's/42\.7\.7/42.7.15/' ci/fees-desk/api/pom.xml; commit "A driver without known weaknesses"; push guards
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 2)" "with a new driver it passes"
merge "$n"; say SUCCESS "$(main $((now + 1)))" "the first signed release"
check18 6 "no bad request yet"
# the secret
g switch -q reminder; g rebase -q main
says 1 "leaks found: 1" "the secret is found on the own machine" in_project ./scripts/guard.sh secrets; keeplog leak.txt
push reminder; n=$(request reminder)
say FAILURE "$(wait_number "job/fees/job/PR-$n" 1)" "a secret is stopped"
sed -i 's/"SK[0-9a-f]*"/os.environ["SMS_KEY"]/; s/^SMS_KEY/import os\n\nSMS_KEY/' ci/fees-desk/worker/reminder.py; commit "Take the key out"; push reminder
say FAILURE "$(wait_number "job/fees/job/PR-$n" 2)" "a second commit does not help"
g reset -q --soft main; commit "Remind parents by SMS"; g push -q --force "http://$u:$(password)@gitea:3000/$u/fees-desk.git" reminder 2>/dev/null
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 3)" "a new history passes"
merge "$n"; say SUCCESS "$(main $((now + 2)))" "main is green"
# the library
g switch -q classes; g rebase -q main; push classes; n=$(request classes)
say FAILURE "$(wait_number "job/fees/job/PR-$n" 1)" "a weak library is stopped"
sed -i 's/PyYAML==5.3.1/PyYAML==6.0.5/' ci/fees-desk/worker/requirements.txt; commit "PyYAML 6.0.5"; push classes
say SUCCESS "$(wait_number "job/fees/job/PR-$n" 2)" "a new version passes"
merge "$n"; say SUCCESS "$(main $((now + 3)))" "main is green again"
before=$(docker ps -q | sort; last job/fees/job/main); check18 10 "correct answer"
say "$before" "$(docker ps -q | sort; last job/fees/job/main)" "the checker changes nothing"
check18 0 "another learner's work" someone-else
v=$(g tag --points-at main | tr -d v); [ -n "$v" ] || { g fetch -q "http://$u:$(password)@gitea:3000/$u/fees-desk.git" --tags; v=$(g tag --points-at main | tr -d v); }
verify() { docker run --rm --network host -v "$t/ci/fees-desk/cosign.pub:/k.pub:ro" ghcr.io/sigstore/cosign/cosign:v3.1.7 verify --key /k.pub --rekor-threshold=0 "$1"; }
says 0 "signatures were verified" "anybody can verify the release $v" verify "localhost:5000/fees-web:$v"; keeplog verify.txt
says 10 "no signatures found" "an older release has no signature" verify "localhost:5000/fees-web:1.2.1"
