"""A customer of the platform: he orders a service, waits, and looks at what he gets."""
import base64
import json
import os
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

user, code = sys.argv[1], sys.argv[2]
keys = Path(os.environ.get("GITOPS_KEYS", Path.home() / ".gitops-lab"))
password = Path("ci/secrets/admin_password").read_text()
direct = urllib.request.build_opener(urllib.request.ProxyHandler({})).open
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def thing(*words):
    done = run("kubectl", "--context", "kind-devops", "get", *words, "-o", "json")
    return json.loads(done.stdout) if done.returncode == 0 else {}


def gitea(path):
    request = urllib.request.Request("http://gitea:3000/api/v1" + path)
    request.add_header("Authorization", "Basic " + base64.b64encode(f"{user}:{password}".encode()).decode())
    try:
        with direct(request, timeout=20) as answer:
            return json.loads(answer.read())
    except (urllib.error.URLError, ValueError):
        return None


def text(repo, file):
    found = gitea(f"/repos/{repo}/contents/{file}") or {}
    return base64.b64decode(found.get("content") or "").decode()


def page(name):
    done = run("kubectl", "--context", "kind-devops", "get", "--raw",
               f"/api/v1/namespaces/services/services/{name}:80/proxy/")
    try:
        return json.loads(done.stdout)
    except ValueError:
        return {}


def signed(image):
    done = run("docker", "run", "--rm", "--network", "host", "--volume", f"{keys}/cosign.pub:/k.pub:ro",
               "ghcr.io/sigstore/cosign/cosign:v3.1.7", "verify", "--key", "/k.pub", "--rekor-threshold=0",
               image.replace("registry.local/", "localhost:5000/"))
    return done.returncode == 0


def check(points, words, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {words}", flush=True)


if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")

services = [r["name"] for r in gitea("/orgs/services/repos?limit=50") or [] if not r["archived"]]
entries = {f["name"][:-5]: f for f in gitea(f"/repos/{user}/fees-prod/contents/services") or []
           if f["name"].endswith(".yaml")}
owners = {n: re.search(r"^owner: *(\S+)", text(f"{user}/fees-prod", f"services/{n}.yaml"), re.M) for n in entries}
by_robot = [n for n in entries if (gitea(f"/repos/{user}/fees-prod/commits?path=services/{n}.yaml&limit=1&stat=false")
                                   or [{}])[0].get("commit", {}).get("author", {}).get("name") == "robot"]
check(1, f"the catalog has {len(entries)} services, each with an owner, written by the robot",
      len(entries) >= 2 and all(owners.values()) and len(by_robot) == len(entries))

well = []
for name in services:
    d = thing("deployment", name, "-n", "services")
    image = d["spec"]["template"]["spec"]["containers"][0]["image"] if d else ""
    newest = len(gitea(f"/repos/services/{name}/commits?limit=50&stat=false&files=false") or [])
    if (image.endswith(f":1.{newest}") and page(name).get("version") == f"1.{newest}"
            and d["status"].get("availableReplicas", 0) >= 1 and signed(image)):
        well.append(name)
check(2, f"in production with their newest commit, and signed: {len(well)} of {len(services)}",
      len(well) == len(services) >= 2)

pin = r"@Library\('path@(v\d+)'\)"
fixed = {n: re.search(pin, text(f"services/{n}", "Jenkinsfile")) for n in services}
tags = {t["name"] for t in gitea("/repos/platform/path/tags") or []}
model = re.search(pin, text("platform/template", "Jenkinsfile"))
check(1, "every service names a version of the path, and so does the template",
      bool(services) and all(m and m[1] in tags for m in [*fixed.values(), model]))

before = len(gitea("/orgs/services/repos?limit=50") or [])
bad = [run("./new-service", *words) for words in
       (["Check_1", "--owner", "checker", "--about", "A name that nobody can use"],
        ["check-no-owner", "--about", "A service that belongs to nobody"],
        ["check-no-text", "--owner", "checker"])]
check(1, "new-service refuses a bad name, a missing owner, and a missing text",
      all(d.returncode != 0 for d in bad) and len(gitea("/orgs/services/repos?limit=50") or []) == before)

name = "check-" + secrets.token_hex(3)
print(f"        ordering {name} ...", flush=True)
begin, seen = time.time(), {}
ordered = run("./new-service", name, "--owner", "checker", "--about", "An order of the checker")
while ordered.returncode == 0 and time.time() < begin + 600 and seen.get("service") != name:
    time.sleep(3)
    seen = page(name)
took = time.time() - begin
check(3, f"from the order to production without a hand: {took / 60:.1f} minutes"
      if seen else f"the order did not arrive in production: {(ordered.stderr or 'ten minutes are over').strip()[-80:]}",
      seen.get("service") == name)
d = thing("deployment", name, "-n", "services").get("spec", {}).get("template", {}).get("spec", {})
box = (d.get("containers") or [{}])[0]
check(1, "it is safe without having asked: signed, limited, closed, not root",
      bool(d) and signed(box["image"]) and "memory" in box["resources"].get("limits", {})
      and box["securityContext"].get("readOnlyRootFilesystem") is True and bool(thing("networkpolicy", name, "-n", "services")))
if ordered.returncode == 0:
    gone = run("./new-service", "--retire", name).returncode == 0
    begin = time.time()
    while gone and time.time() < begin + 300 and thing("deployment", name, "-n", "services"):
        time.sleep(3)
    kept = (gitea(f"/repos/services/{name}") or {}).get("archived") is True
    check(1, "retired: gone from production, and its code is in the archive",
          gone and kept and not thing("deployment", name, "-n", "services"))
else:
    check(1, "retired: gone from production, and its code is in the archive", False)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
