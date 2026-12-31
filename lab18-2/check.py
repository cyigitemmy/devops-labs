"""Compares the repository, Argo CD and the cluster."""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request
from base64 import b64encode
from pathlib import Path

user, code = sys.argv[1], sys.argv[2]
keys = Path(os.environ.get("GITOPS_KEYS", Path.home() / ".gitops-lab"))
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def kube(*words):
    return run("kubectl", "--context", "kind-devops", *words)


def thing(*words):
    done = kube("get", *words, "-o", "json")
    return json.loads(done.stdout) if done.returncode == 0 else {}


def git_server(path, name, password):
    request = urllib.request.Request(f"http://127.0.0.1:3001/api/v1/repos/{user}/fees-prod{path}", headers={
        "Authorization": "Basic " + b64encode(f"{name}:{password}".encode()).decode()})
    try:
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=10) as answer:
            return json.load(answer)
    except (OSError, ValueError):
        return {}


def show(path):
    return run("git", "show", f"origin/main:{path}").stdout


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


run("git", "fetch", "-q", "origin")
if code not in show("platform/config.yaml"):
    sys.exit(f"This is not the repository of {user}. Are you in the folder gitops?\nScore 0/10")
apps = {a["metadata"]["name"]: a for a in thing("applications", "-n", "argocd").get("items", [])}
if not apps:
    sys.exit("Argo CD looks after nothing yet.\nScore 0/10")

head = run("git", "rev-parse", "origin/main").stdout.strip()
wanted = ["root", "platform", "queue", "api", "worker", "web"]


def quiet(name):
    s = apps.get(name, {}).get("status", {})
    return s.get("sync", {}).get("status") == "Synced" and s.get("health", {}).get("status") == "Healthy"


def current(name):
    return apps.get(name, {}).get("status", {}).get("sync", {}).get("revision") == head


for _ in range(36):            # Argo CD looks into Git once a minute, and a start takes time
    if all(current(n) and quiet(n) for n in wanted):
        break
    time.sleep(5)
    apps = {a["metadata"]["name"]: a for a in thing("applications", "-n", "argocd").get("items", [])}
good = [n for n in wanted if quiet(n) and current(n)]
check(2, f"six applications are in step with Git, and healthy: {len(good)} of 6", len(good) == 6)
auto = {n: apps.get(n, {}).get("spec", {}).get("syncPolicy", {}).get("automated", {}) for n in wanted}
lazy = [n for n in wanted if not auto[n].get("prune")]
check(1, "what is deleted in Git, is deleted in the cluster" + (f" (not {', '.join(lazy)})" if lazy else ""), not lazy)

log = run("git", "log", "--format=%s", "origin/main", "--", "values/web.yaml").stdout.splitlines()
tag = (re.findall(r"^tag:\s*\"?([\w.]+)", show("values/web.yaml"), re.M) or ["?"])[0]
web = thing("deployment", "web", "-n", "fees")
image = web["spec"]["template"]["spec"]["containers"][0]["image"] if web else ""
check(1, f"a commit brought {tag}, and git revert took a release back",
      tag == "1.3.2" and ":1.3.2" in image and any(s.startswith("Revert ") for s in log))

copies = int((re.findall(r"^replicas:\s*(\d+)", show("values/web.yaml"), re.M) or [1])[0])
healed = None
if web and copies > 1:
    kube("scale", "deployment/web", "-n", "fees", "--replicas=1")
    begin = time.time()
    while time.time() - begin < 330 and healed is None:      # it waits longer after each repair
        if thing("deployment", "web", "-n", "fees")["spec"]["replicas"] == copies:
            healed = time.time() - begin
        time.sleep(0.5)
    if healed is None:                                       # leave no damage behind
        kube("scale", "deployment/web", "-n", "fees", f"--replicas={copies}")
check(2, "a change by hand is undone" + (f", after {max(healed, 1):.0f} s" if healed is not None else ": no"),
      healed is not None)


def try_pod(version):
    pod = {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": "try", "namespace": "fees"}, "spec": {
        "securityContext": {"runAsNonRoot": True, "runAsUser": 1000, "seccompProfile": {"type": "RuntimeDefault"}},
        "containers": [{"name": "try", "image": f"registry.local/fees-web:{version}",
                        "resources": {"requests": {"cpu": "1m", "memory": "8Mi"}, "limits": {"memory": "8Mi"}},
                        "securityContext": {"allowPrivilegeEscalation": False, "capabilities": {"drop": ["ALL"]}}}]}}
    return subprocess.run(["kubectl", "--context", "kind-devops", "create", "--dry-run=server", "-f", "-"],
                          input=json.dumps(pod), capture_output=True, text=True)


signed, unsigned = try_pod("1.3.2"), try_pod("1.3.1")
check(2, "a signed image may start, and an image without a signature may not",
      signed.returncode == 0 and unsigned.returncode != 0 and "only-signed" in unsigned.stderr)

reader = (keys / "reader").read_text() if (keys / "reader").exists() else ""
rights = git_server("", "argocd", reader).get("permissions", {})
check(1, "Argo CD may read the repository, and not write", rights.get("pull") is True and rights.get("push") is False)
everything = run("git", "log", "-p", "--all", "--format=%H").stdout
secrets = [f.name for f in keys.glob("*") if f.name in ("owner", "reader", "database", "cosign_password")
           and f.read_text().strip() in everything]
check(1, "no password and no private key lies in Git" + (f": {secrets[0]} does" if secrets else ""),
      not secrets and "PRIVATE KEY" not in everything and not re.search(r"^\+kind: Secret\s*$", everything, re.M))
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
