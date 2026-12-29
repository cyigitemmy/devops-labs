#!/usr/bin/env bash
# Author's test: a folder and a small web server take the place of GitHub.
# It proves that check.sh accepts the right answer and rejects wrong ones.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); t=$(mktemp -d); cd "$t" || exit 1; bad=0
mkdir -p web/ada api
cat > server.py <<'P'
import http.server, os, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        name = "rules" if "/rules/" in self.path else "branch"
        try: body = open(f"api/{name}", "rb").read()
        except OSError: self.send_error(404); return
        self.send_response(200); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H); print(s.server_port, flush=True); s.serve_forever()
P
python3 server.py > port & server=$!; trap 'kill $server; rm -rf "$t"' EXIT
until [ -s port ]; do sleep 0.1; done
export GITHUB_WEB="file://$t/web" GITHUB_API="http://127.0.0.1:$(cat port)"
export GIT_CONFIG_GLOBAL="$t/config"
git config --global user.name ada-dev; git config --global user.email ada@example.com
git config --global init.defaultBranch main; git config --global advice.detachedHead false
R=web/ada/devops-portfolio
expect() {  # expect <score> <case> [username]
  local out got; out=$("$here/check.sh" "${3:-ada-dev}" ada)
  got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "$got" = "$1" ]; then echo "ok    $2: ${got:-no score}"
  else echo "WRONG $2: $got, expected $1"; echo "$out"; bad=1; fi; }
rule() { echo "{\"name\": \"main\", \"protected\": $1}" > api/branch; rm -f api/rules; }
publish() { git push -q --mirror "$t/$R" 2>/dev/null; }

# build [option...]: does the laboratory, with the named mistakes
build() {
  local o=" $* "; rm -rf "$R" p; git init -q --bare "$R"; rule true
  "$here/start.sh" ada-dev p >/dev/null; cd p || exit 1; git init -q
  [[ $o == *" noignore "* ]] || printf '.env\n*.log\n' > .gitignore
  if [[ $o == *" secret "* ]]; then git add -f .env README.md; else git add README.md; fi
  [ -f .gitignore ] && git add .gitignore
  git commit -qm "Add a README and ignore private files"
  if [[ $o == *" removed "* ]]; then git add -f .env; git commit -qm "Add the settings"; git rm -q --cached .env; git commit -qm "Remove the settings again"; fi
  git switch -qc add-monitor
  echo a > monitor.txt; git add monitor.txt
  if [[ $o == *" poor "* ]]; then git commit -qm "update"; else git commit -qm "Add the health monitor from Chapter 4"; fi
  if [[ $o != *" single "* ]]; then echo b >> README.md; git commit -qam "Describe the health monitor in the README"; fi
  local head; head=$(git rev-parse HEAD)
  git switch -q main
  if [[ $o == *" direct "* ]]; then git merge -q --ff-only add-monitor
  else git merge -q --no-ff -m "Merge pull request #1 from ada/add-monitor" add-monitor
       git update-ref refs/pull/1/head "$head"; fi
  if [[ $o == *" lighttag "* ]]; then git tag v1.0.0; else git tag -a v1.0.0 -m "First release"; fi
  publish; cd ..
}
expect "" "no repository"
git init -q --bare "$R"; rule false; git clone -q "$R" e 2>/dev/null
(cd e && echo hello > README.md && git add . && git commit -qm x && git push -q origin main 2>/dev/null)
expect 0 "an empty portfolio"
build; expect 10 "correct answer"
expect 0 "another learner's work" someone-else
build; rule false; expect 8 "main is not protected"
echo '[{"type": "pull_request", "ruleset_id": 1}]' > api/rules; expect 10 "protected by a ruleset"
build direct;   expect 7 "pushed to main without a pull request"
build poor;     expect 9 "a commit message that says nothing"
build single;   expect 9 "only one commit in the pull request"
build noignore; expect 9 "no .gitignore"
build secret;   expect 8 "the password was published"
build removed;  expect 8 "the password was published, then deleted"
build lighttag; expect 9 "a lightweight tag"
exit "$bad"
