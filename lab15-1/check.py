"""Looks at the servers and at the playbook in this folder. It changes nothing."""
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

user, code = sys.argv[1:3]
servers = {"web1": "10.15.0.11", "web2": "10.15.0.12"}
os.environ.update(ANSIBLE_NOCOLOR="1", ANSIBLE_FORCE_COLOR="0")
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def inside(name, command):
    return run("docker", "exec", name, "bash", "-c", command).stdout.strip()


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def page(address, path="/"):
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open(f"http://{address}{path}", timeout=5) as answer:
            return answer.read().decode()
    except (OSError, ValueError):
        return ""


def recap(text):
    """{server: {ok: 12, changed: 0, ...}} from the last lines of a playbook"""
    return {m[1]: {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", m[2])}
            for m in re.finditer(r"^(\w+)\s+: (ok=.*)$", text, re.M)}


if not Path("inventory.yaml").exists() or not any(code in page(a) for a in servers.values()):
    print(f"There is no inventory.yaml here, or no server shows a page with the code {code}.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

groups = json.loads(run("ansible-inventory", "--list").stdout or "{}")
trial = recap(run("ansible-playbook", "site.yaml", "--check").stdout)
health = {n: json.loads(page(a, "/health") or "{}") for n, a in servers.items()}


def quiet():
    return (set(trial) == set(servers)
            and all(t["changed"] == t["failed"] == t["unreachable"] == 0 and t["ok"] >= 12 for t in trial.values()))


def strict_ssh():
    text = "".join(p.read_text() for p in Path(".").glob("*.cfg")) + Path("inventory.yaml").read_text()
    known = Path("known_hosts").read_text() if Path("known_hosts").exists() else ""
    return (not re.search(r"host_key_checking\s*=\s*(false|no|0)|StrictHostKeyChecking[= ]*no", text, re.I)
            and all(a in known for a in servers.values()))


def careful_service(name):
    owner = inside(name, "ps -o user= -p $(systemctl show -p MainPID --value noticeboard)")
    return owner.startswith("noticeb") and inside(name, "stat -c '%a %U' /etc/noticeboard/staff-token") == "600 root"


check(1, "both web servers stand in the group 'web' of the inventory",
      set(groups.get("web", {}).get("hosts", [])) == set(servers))
check(2, "both show the page of your school, with version 1.1",
      all(code in page(a) and health[n].get("version") == "1.1" for n, a in servers.items()))
check(2, "a second run has nothing to change", quiet())
check(1, "version 1.0 was there before, and the way back is still there",
      all(inside(n, "ls /opt/noticeboard/releases").split() == ["1.0", "1.1"] for n in servers))
check(1, "the service has its own user, and only root may read the password", all(map(careful_service, servers)))
check(1, "SSH accepts no passwords, and Ansible accepts no strange server", strict_ssh() and all(
    "passwordauthentication no" in inside(n, "/usr/sbin/sshd -T") for n in servers))
check(1, "noticeboard and nginx start at every boot", all(
    inside(n, "systemctl is-enabled noticeboard nginx").split() == ["enabled"] * 2 for n in servers))
check(1, "ansible-lint finds nothing", run("ansible-lint", "--offline", "-q").returncode == 0)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
