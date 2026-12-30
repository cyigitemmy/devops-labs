"""Looks at the servers, at Git and at Jenkins. It changes nothing."""
import base64
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

user, code, ci = sys.argv[1:4]
web = {"web1": "10.15.0.11", "web2": "10.15.0.12"}
os.environ.update(ANSIBLE_NOCOLOR="1", ANSIBLE_FORCE_COLOR="0")
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True, errors="replace")


def inside(name, command):
    return run("docker", "exec", name, "bash", "-c", command).stdout.strip()


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def door():
    try:
        with opener.open("http://10.15.0.10/", timeout=5) as answer:
            return answer.headers.get("X-Server", ""), answer.read().decode()
    except (OSError, ValueError):
        return "", ""


def jenkins(path):
    """One question to Jenkins, as its administrator"""
    try:
        password = Path(ci, "secrets/admin_password").read_text().strip()
        question = urllib.request.Request(f"http://jenkins:8088/job/school-servers/{path}")
        question.add_header("Authorization", "Basic " + base64.b64encode(f"admin:{password}".encode()).decode())
        with opener.open(question, timeout=20) as answer:
            return answer.read().decode(errors="replace")
    except (OSError, ValueError):
        return ""


pages = [door() for _ in range(8)]
if not all(code in text for _, text in pages):
    print(f"The door (10.15.0.10) does not show the page with the code {code}.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

trial = run("ansible-playbook", "site.yaml", "--check").stdout
recap = re.findall(r"^(\w+)\s+: ok=(\d+)\s+changed=(\d+)\s+unreachable=(\d+)\s+failed=(\d+)", trial, re.M)
token = inside("web1", "cat /etc/noticeboard/staff-token")
releases = {n: inside(n, "ls /opt/noticeboard/releases").split() for n in web}
head = run("git", "rev-parse", "HEAD").stdout.strip()
builds = []
for b in json.loads(jenkins("api/json?tree=builds[number,result,actions[lastBuiltRevision[SHA1]]]") or "{}").get("builds", []):
    commit = next((a["lastBuiltRevision"]["SHA1"] for a in b["actions"] if a.get("lastBuiltRevision")), "")
    builds.append((b["number"], b["result"], commit))


def quiet():
    return {r[0] for r in recap} == {"door", *web} and all(r[2:] == ("0", "0", "0") for r in recap)


def roles():
    return all(Path("roles", r, "tasks/main.yaml").exists() for r in ("base", "noticeboard", "door"))


def secret():
    """The token of the servers is in no commit, and a file with an encrypted value is."""
    if len(token) < 12 or token != inside("web2", "cat /etc/noticeboard/staff-token"):
        return False
    history = run("git", "log", "--all", "-p", "--no-color").stdout
    vaults = [f for f in run("git", "ls-files").stdout.split()
              if Path(f).is_file() and Path(f).read_text(errors="replace").startswith("$ANSIBLE_VAULT;")]
    return bool(vaults) and token not in history


def came_back():
    """1.2 was tried on the first server only, and is live nowhere."""
    return ("1.2" in releases["web1"] and "1.2" not in releases["web2"]
            and all(inside(n, "readlink /opt/noticeboard/current") == "releases/1.3" for n in web))


logs = [jenkins(f"{n}/consoleText") for n, _, _ in builds[:10]]
check(1, "the door leads to both web servers", {n for n, _ in pages} == set(web))
check(2, "three roles, and a second run has nothing to change on three servers", roles() and quiet())
check(2, "the password of the staff is encrypted, and in no old version either", secret())
check(1, "version 1.2 was stopped at the first server; 1.3 is live on both", came_back())
check(2, "Jenkins has set up the servers from your newest commit",
      any(result == "SUCCESS" and commit == head and head for _, result, commit in builds))
check(1, "a build has failed, and nothing secret is in the logs", any(r == "FAILURE" for _, r, _ in builds)
      and all(logs) and token and not any(token in text for text in logs))
check(1, "ansible-lint finds nothing", run("ansible-lint", "--offline", "-q").returncode == 0)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
