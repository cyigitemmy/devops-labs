#!/usr/bin/env bash
# Author's test of Laboratory 15.1 with real servers in containers. Needs Docker, sudo
# and the internet. THEN=<file> goes on with the tests in that file (Laboratory 15.2).
# OUT=<folder> keeps what the learner would see.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; t=$(mktemp -d); chmod 755 "$t"
export ANSIBLE_NOCOLOR=1 ANSIBLE_PRIVATE_KEY_FILE=$t/key no_proxy="gitea,jenkins,127.0.0.1,localhost,10.15.0.10,10.15.0.11,10.15.0.12"
unset ANSIBLE_FORCE_COLOR
if [ -n "${GITHUB_ACTIONS:-}" ]; then  # these machines have an Ansible of their own
  "$here/tools.sh" || exit 1; export PATH=/opt/ansible/bin:$PATH
  # Jenkins connects by SSH, and finds the programs of /opt/pipx_bin first
  for p in /opt/pipx_bin/ansible*; do p=${p##*/}
    [ ! -x "/opt/ansible/bin/$p" ] || sudo ln -sf "/opt/ansible/bin/$p" /opt/pipx_bin/; done; fi
ansible --version | head -n 1
finish() { "$here/servers.sh" down >/dev/null; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -40 "$t/log" | cut -c1-300; bad=1; finish; }
keep() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
expect() {  # expect <laboratory> <score> <description> [username]
  local out got; out=$("$labs/lab$1/check.sh" "${4:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$2" ]; then echo "ok    $1 $3: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check$1-$2.txt"
  else echo "WRONG $1 $3: ${got:-none}, expected $2"; echo "$out"; bad=1; fi; }
play() {  # play <number of changes on web1, or -> <description> [options]
  local got; ansible-playbook site.yaml "${@:3}" >"$t/log" 2>&1; keep "$t/log" "play-${2// /-}.txt"
  got=$(sed -nE 's/^web1 .*changed=([0-9]+).*failed=([0-9]+).*/\1 \2/p' "$t/log")
  if [ "$got" = "$1 0" ] || { [ "$1" = - ] && [ "${got#* }" = 0 ]; }; then echo "ok    $2: ${got% *} changes"
  else echo "WRONG $2: '$got', expected '$1 0'"; tail -30 "$t/log" | cut -c1-300; bad=1; fi; }
version() { sed -i "s/^noticeboard_version:.*/noticeboard_version: \"$1\"/" "$2"; }

"$here/servers.sh" down >/dev/null; ssh-keygen -q -t ed25519 -N '' -f "$t/key"; cd "$t" || exit 1
"$here/start.sh" $u || exit 1; "$here/servers.sh" up servers "$t/key.pub" >"$t/log" 2>&1 || stop "servers.sh"
cd servers || exit 1; expect 15-1 0 "empty servers"
cp -r "$here/solution/." .; ansible web -m ansible.builtin.ping >"$t/log" 2>&1 || stop "ping"; keep "$t/log" ping.txt
echo "10.15.0.11 $(cut -d' ' -f1,2 "$t/key.pub")" > "$t/strange"; cp known_hosts "$t/known"; cp "$t/strange" known_hosts
ansible web1 -m ansible.builtin.ping -e '{"ansible_ssh_common_args": "-o ControlPath=none"}' >"$t/log" 2>&1; keep "$t/log" strange.txt
if grep -q "Host key verification failed" "$t/log"; then echo "ok    a strange server is refused"; else echo "WRONG strange server"; tail -5 "$t/log"; bad=1; fi
cp "$t/known" known_hosts
play - "first run"; play 0 "second run"; expect 15-1 7 "version 1.0"
version 1.1 group_vars/web.yaml; play - "trial run" --check --diff; expect 15-1 5 "1.1 is only written"
play - "new version"; play 0 "nothing to do"; expect 15-1 10 "correct answer"; expect 15-1 0 "another learner's work" someone-else
# somebody works by hand
docker exec web2 bash -c 'echo PORT=9999 > /etc/noticeboard/settings.env; systemctl stop nginx; useradd stranger'
expect 15-1 6 "web2 was changed by hand"; play 0 "repair"; expect 15-1 10 "repaired"
docker exec web2 id stranger >/dev/null && echo "ok    Ansible does not see a user that nobody described"
# weaker answers
echo "host_key_checking = false" >> "$t/x"; sed -i '/^\[defaults\]/a host_key_checking = false' ansible.cfg; expect 15-1 9 "no check of the servers"
sed -i '/host_key_checking/d' ansible.cfg
cp site.yaml "$t/site"; sed -i 's/^  handlers:/    - name: Remember the day\n      ansible.builtin.shell: date >> \/var\/log\/ansible-days\n\n  handlers:/' site.yaml
expect 15-1 9 "a task that is never finished"; play 1 "a shell task changes always"; cp "$t/site" site.yaml
docker restart web1 >/dev/null; sleep 6; for _ in {1..20}; do curl -fs http://10.15.0.11/health >/dev/null && break; sleep 1; done; expect 15-1 10 "after a restart of web1"
# the planted fault: a notice is lost when a later task fails
cp site.yaml "$t/site"; sed -i 's/^noticeboard_port:.*/noticeboard_port: 8091/' group_vars/web.yaml
sed -i 's/^    - name: Describe the page for nginx/    - name: A task that fails\n      ansible.builtin.command: "false"\n\n    - name: Describe the page for nginx/' site.yaml
ansible-playbook site.yaml >"$t/log" 2>&1; cp "$t/site" site.yaml; ansible-playbook site.yaml >"$t/log" 2>&1; keep "$t/log" lost.txt
if grep -q "^web1 .*failed=1" "$t/log" && docker exec web1 grep -q 8091 /etc/noticeboard/settings.env; then echo "ok    the lost restart: the file is new, and the service is old"; else echo "WRONG lost restart"; tail -5 "$t/log"; bad=1; fi
docker exec web1 systemctl restart noticeboard; docker exec web2 systemctl restart noticeboard; sleep 2
sed -i 's/^noticeboard_port:.*/noticeboard_port: 8090/' group_vars/web.yaml; play - "back to the old port"; expect 15-1 10 "everything back"
# shellcheck disable=SC1090
[ -z "${THEN:-}" ] || . "$THEN"
finish
