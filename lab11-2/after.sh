# The author's test of Laboratory 11.2. The test of Chapter 9 reads it after its
# part 9.2, so that Jenkins, Gitea and a released project are there. See test_check.sh.
# shellcheck shell=bash disable=SC2154,SC2034
here11=$labs/lab11-2; echo "== 11.2"
sudo rm -rf /srv/fees-desk
expect 11-2 0 "no production"
"$here11/start.sh" "$u" || stop "start.sh"
change() {  # change <branch> <text>: request, merge, and wait for the build of main
  commit "$2"; push "$1"; n=$(request "$1")
  say SUCCESS "$(wait_number "job/fees/job/PR-$n" 1)" "request $1 is green"
  merge "$n"; }
main() { wait_number job/fees/job/main "$1"; }
main_now=$(last job/fees/job/main | cut -d' ' -f1)

g switch -qc deploy; cp -r "$here11/app/." ci/fees-desk/; echo 1.3 > ci/fees-desk/VERSION
(cd ci/fees-desk && "$here11/solution/pipeline.sh"); change deploy "Deploy from the pipeline"
say SUCCESS "$(main $((main_now + 1)))" "the first deployment"
"$here11/users.sh" 900 > "$t/users.log" & families=$!; sleep 8
expect 11-2 6 "one version, no fault yet, nothing to go back to"
g switch -qc family; (cd ci/fees-desk && "$here11/solution/change.sh" search); change family "Search for a family"
say FAILURE "$(main $((main_now + 2)))" "the bad version is taken back"
say 1.3.0 "$(curl -s -o /dev/null -w '%header{x-version}' http://127.0.0.1:8090/)" "the old version is live again"
expect 11-2 6 "rolled back, not repaired"
"$labs/lab11-2/app/deploy/rollback.sh" >/dev/null 2>&1 && { echo "WRONG rollback to a bad version"; bad=1; }
g switch -qc repair; (cd ci/fees-desk && "$here11/solution/change.sh" repair); change repair "Search also for single names"
say SUCCESS "$(main $((main_now + 3)))" "the repaired version is live"
kill "$families"; sleep 1; cat "$t/users.log" > "${OUT:-/tmp}/users.log"
wrong=$(grep -oE 'failed: [0-9]+' "$t/users.log" | awk '{s += $2} END {print s}')
if [ "$wrong" -ge 3 ] && [ "$wrong" -le 12 ]; then echo "ok    only $wrong requests failed"; else echo "WRONG $wrong requests failed"; tail -n 40 "$t/users.log"; bad=1; fi
expect 11-2 10 "correct answer"; expect 11-2 0 "another learner's work" someone-else
begin11=$(date +%s%N); (cd ci/fees-desk && ./deploy/rollback.sh); echo "rollback by hand: $((($(date +%s%N) - begin11) / 1000000)) ms"
expect 11-2 7 "the old version, by hand"
(cd ci/fees-desk && ./deploy/rollback.sh); expect 11-2 10 "and back again"
sudo chmod 644 /srv/fees-desk/.env; expect 11-2 9 "everybody may read the password"
before=$(cat /srv/fees-desk/history.txt /srv/fees-desk/live)
build fees/job/main; say SUCCESS "$(main $((main_now + 4)))" "the same version built again"
say "$before" "$(cat /srv/fees-desk/history.txt /srv/fees-desk/live)" "it is not deployed twice"
(cd ci/fees-desk && ./deploy/deploy.sh 9.9.9 >/dev/null 2>&1) && { echo "WRONG 9.9.9 does not exist"; bad=1; }
say "REFUSED 9.9.9" "$(tail -n 1 /srv/fees-desk/history.txt | awk '{print $3, $4}')" "a version that does not start is refused"
say 1.3.2 "$(curl -s -o /dev/null -w '%header{x-version}' http://127.0.0.1:8090/)" "and nobody has seen it"
[ -z "${OUT:-}" ] || cp /srv/fees-desk/history.txt "$OUT/"
echo yes | "$here11/cleanup.sh" >/dev/null; [ ! -e /srv/fees-desk ] || { echo "WRONG cleanup"; bad=1; }
