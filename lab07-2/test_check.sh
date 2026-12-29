#!/usr/bin/env bash
# Author's test. On GitHub it installs the real Nexus with the model answer.
# Elsewhere, fake_nexus.py takes its place. See also lab07-1/test_check.sh.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0; fake=""
trap 'stop; rm -rf "$t"' EXIT
# GitHub's machines have several Java versions; Java 21 is the oldest that fits.
[ -z "${JAVA_HOME_21_X64:-}" ] || export JAVA_HOME=$JAVA_HOME_21_X64 PATH=$JAVA_HOME_21_X64/bin:$PATH
export GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name ada-dev; git config --global user.email ada@example.com
git config --global advice.detachedHead false
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}")
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: $got/10"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
stop() { [ -z "$fake" ] || { kill "$fake"; wait "$fake"; fake=""; } 2>/dev/null; }

"$here/../lab07-1/start.sh" ada-dev > /dev/null
[ -z "${POM_SED:-}" ] || sed -i "$POM_SED" fee-rules/java/pom.xml
(cd fee-rules && "$here/../lab07-1/solution/release.sh") || exit 1
"$here/start.sh" > /dev/null; . ./nexus.env
publish() { "$here/solution/publish.sh" > publish.log 2>&1 || { [ "${1:-}" = quiet ] || cat publish.log; return 1; }; }

if [ -n "${GITHUB_ACTIONS:-}" ]; then
  mkdir download; (cd download && "$here/solution/install.sh") || exit 1
  begin=$(date +%s); api=$NEXUS_URL/service/rest/v1
  until [ "$(curl -s -o /dev/null -w '%{http_code}' "$api/status")" = 200 ]; do
    [ $(($(date +%s) - begin)) -lt 600 ] || { sudo tail -50 /opt/sonatype/sonatype-work/nexus3/log/nexus.log; exit 1; }
    sleep 3; done
  seconds=$(($(date +%s) - begin))
  first=$(sudo cat /opt/sonatype/sonatype-work/nexus3/admin.password)
  curl -fsS -u "admin:$first" -X PUT -H 'Content-Type: text/plain' -d "$ADMIN_PASSWORD" \
    "$api/security/users/admin/change-password" || exit 1
  curl -fsS -u "admin:$ADMIN_PASSWORD" "$api/system/eula" |
    python3 -c 'import json, sys; d = json.load(sys.stdin); d["accepted"] = True; print(json.dumps(d))' > eula.json
  curl -fsS -u "admin:$ADMIN_PASSWORD" -X POST -H 'Content-Type: application/json' -d @eula.json "$api/system/eula" || exit 1
  curl -fsS -u "admin:$ADMIN_PASSWORD" -X PUT -H 'Content-Type: application/json' -o /dev/null \
    -d '{"enabled": false, "userId": "anonymous", "realmName": "NexusAuthorizingRealm"}' "$api/security/anonymous" || exit 1
  "$here/configure.sh" || exit 1
  "$here/configure.sh" | grep -c '^exists: ' | grep -qx 6 || { echo "WRONG configure.sh cannot be repeated"; bad=1; }
  expect 3 "nothing published yet"
  publish || bad=1
  expect 10 "correct answer, with the real Nexus"
  publish quiet && { echo "WRONG the same version could be published twice"; bad=1; }
  expect 0 "another learner's work" someone-else
  pid=$(pgrep -u nexus -f java | head -1)
  memory=$(awk '/VmRSS/ {print int($2 / 1024)}' "/proc/$pid/status"); peak=$(awk '/VmHWM/ {print int($2 / 1024)}' "/proc/$pid/status")
  echo "::notice title=Laboratory 7.2 with the real Nexus::ready after $seconds s; memory now $memory MB, at most $peak MB; $(tr '\n' ' ' < <("$here/check.sh" ada-dev | tail -1)); $(tail -1 publish.log | cut -c1-150)"
  sudo du -sh /opt/sonatype; sudo systemctl disable --now nexus
  exit "$bad"
fi

serve() { stop; python3 "$here/fake_nexus.py" 8081 "$ADMIN_PASSWORD" "$@" & fake=$!; sleep 1; }
expect 0 "Nexus is not running"
serve; expect 3 "nothing done"
"$here/configure.sh" > /dev/null; expect 3 "nothing published yet"
"$here/configure.sh" | grep -c '^exists: ' | grep -qx 6 || { echo "WRONG configure.sh cannot be repeated"; bad=1; }
publish; expect 10 "correct answer"
publish quiet && { echo "WRONG the same version could be published twice"; bad=1; }
expect 0 "another learner's work" someone-else
(cd fee-rules && cp ../nexus.env . && git add -f nexus.env && git commit -qm x); expect 9 "the passwords were committed"
(cd fee-rules && git reset -q --hard HEAD~1 && git reflog expire --expire=now --all && git gc -q --prune=now)
chmod 644 nexus.env; expect 9 "nexus.env can be read by everybody"; chmod 600 nexus.env
cp fee-rules/release/fee-rules-1*.jar keep; echo x >> "$(ls fee-rules/release/fee-rules-1*.jar)"
expect 6 "another jar than the published one"; cp keep "$(ls fee-rules/release/fee-rules-1*.jar)"
sed 's/allow_once/allow/' "$here/configure.sh" > c.sh; serve; bash c.sh > /dev/null; publish; expect 9 "versions can be replaced"
sed 's/rights browse read)/rights browse read add edit)/' "$here/configure.sh" > c.sh; serve; bash c.sh > /dev/null; publish; expect 9 "reader may upload"
serve 0.0.0.0; "$here/configure.sh" > /dev/null; publish; expect 9 "reachable from everywhere"
exit "$bad"
