"""The last checker. It asks the platform what earlier laboratories asked its parts."""
import base64
import json
import os
import re
import subprocess
import sys
import time
import tomllib
import urllib.error
import urllib.request
import uuid
from datetime import datetime
from pathlib import Path

user, code = sys.argv[1], sys.argv[2]
keys = Path(os.environ.get("GITOPS_KEYS", Path.home() / ".gitops-lab"))
direct = urllib.request.build_opener(urllib.request.ProxyHandler({})).open
sys.path.insert(0, str(Path(__file__).parent.parent / "lab17-1"))
from ask import PROMETHEUS, page, query  # noqa: E402

score = 0


def run(*words, give=None):
    return subprocess.run(words, capture_output=True, input=give)


def kube(*words, give=None):
    return run("kubectl", "--context", "kind-devops", *words, give=give)


def thing(*words):
    done = kube("get", *words, "-o", "json")
    return json.loads(done.stdout) if done.returncode == 0 else {}


def secret(name):
    file = keys / name
    return file.read_text() if file.exists() else ""


def gitea(path):
    request = urllib.request.Request("http://gitea:3000/api/v1" + path)
    request.add_header("Authorization", "Basic " + base64.b64encode(f"{user}:{secret('owner')}".encode()).decode())
    try:
        with direct(request, timeout=20) as answer:
            return json.loads(answer.read())
    except (urllib.error.URLError, ValueError):
        return []


def signed(name):
    return run("docker", "run", "--rm", "--network", "host", "--volume", f"{keys}/cosign.pub:/k.pub:ro",
               "ghcr.io/sigstore/cosign/cosign:v3.1.7", "verify", "--key", "/k.pub", "--rekor-threshold=0",
               "localhost:5000/" + name).returncode == 0


def restic(*words):
    return run("docker", "run", "--rm", "--network", "kind", "--env", "RESTIC_PASSWORD=" + secret("backup_password"),
               "--env", f"RESTIC_REPOSITORY=rest:http://fees:{secret('store_password')}@backup.local:8000/fees",
               "restic/restic:0.20.0", "--no-lock", "--no-cache", *words)


def when(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()


def read(path):
    try:
        return tomllib.loads(Path(path).read_text())
    except (OSError, tomllib.TOMLDecodeError):
        return {}


def words(path):
    return Path(path).read_text() if Path(path).exists() else ""


def opened(snapshot):
    """The payments in one backup, read in a database of its own."""
    name = "check-" + uuid.uuid4().hex[:8]
    dump = restic("dump", snapshot["id"], "fees.dump").stdout
    run("docker", "run", "-d", "--rm", "--name", name, "--env", "POSTGRES_USER=fees", "--env", "POSTGRES_DB=fees",
        "--env", "POSTGRES_HOST_AUTH_METHOD=trust", "postgres:17-alpine")
    try:
        for _ in range(60):
            if run("docker", "exec", name, "pg_isready", "-h", "127.0.0.1", "-U", "fees").returncode == 0:
                break
            time.sleep(1)
        run("docker", "exec", "-i", name, "pg_restore", "-U", "fees", "-d", "fees", "--no-owner", give=dump)
        return set(payments("docker", "exec", name))
    finally:
        run("docker", "rm", "-fv", name)


def payments(*way):
    done = run(*way, "env", "PGOPTIONS=-c statement_timeout=20s", "psql", "-U", "fees", "-d", "fees", "-Atc", "SELECT id || ' ' || md5(student || amount) FROM payments")
    return done.stdout.decode().split("\n")[:-1]


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}", flush=True)


if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")

# 1. One command
built = read("rebuild.toml")
born = [when(thing("namespace", "kube-system").get("metadata", {}).get("creationTimestamp", "1970-01-01T00:00:00Z"))]
for name in ("ci-jenkins-1", "ci-gitea-1"):
    made = run("docker", "inspect", "-f", "{{.Created}}", name).stdout.decode().strip()
    born.append(when(re.sub(r"\.\d+", "", made)) if made else 0)
minutes = (built.get("end", 0) - built.get("begin", 0)) / 60
check(1, f"built from nothing by one command, in {minutes:.0f} minutes",
      bool(built) and all(built["begin"] < b < built["end"] for b in born))

# 2. Everything as in Git
apps = thing("applications.argoproj.io", "-n", "argocd").get("items", [])
well = [a for a in apps if a["status"]["sync"]["status"] == "Synced" and a["status"]["health"]["status"] == "Healthy"]
check(1, f"as in Git, and healthy: {len(well)} of {len(apps)} applications", len(well) == len(apps) >= 10)

# 3. The way of a change
tags = [t["name"][1:] for t in gitea(f"/repos/{user}/fees-desk/tags") if re.fullmatch(r"v[\d.]+", t["name"])]
newest = max(tags, key=lambda v: [int(n) for n in v.split(".")], default="?")
images = [thing("deployment", n, "-n", "fees").get("spec", {}).get("template", {}).get("spec", {})
          .get("containers", [{}])[0].get("image", "") for n in ("web", "api", "worker")]
history = [c["commit"] for c in gitea(f"/repos/{user}/fees-prod/commits?path=values/web.yaml&limit=50&stat=false")]
check(1, f"release {newest} is in production: signed, and brought by the robot",
      bool(tags) and all(i.endswith(":" + newest) for i in images)
      and any(c["author"]["name"] == "robot" and newest in c["message"] for c in history)
      and all(signed(f"fees-{p}:{newest}") for p in ("web", "api", "worker")))

# 4. The guards
pod = json.dumps({"apiVersion": "v1", "kind": "Pod", "metadata": {"name": "stranger", "namespace": "fees"}, "spec": {
    "securityContext": {"runAsNonRoot": True, "runAsUser": 10001, "seccompProfile": {"type": "RuntimeDefault"}},
    "containers": [{"name": "stranger", "image": "registry.local/fees-web:1.3.1", "securityContext": {
        "allowPrivilegeEscalation": False, "capabilities": {"drop": ["ALL"]}}}]}}).encode()
door = kube("create", "--dry-run=server", "-f", "-", give=pod)
hidden = [s for s in map(secret, ("owner", "reader", "database", "backup_password", "store_password", "cosign_password")) if s]
found = [repo for repo in ("company/gitops", "company/path", "company/ci/fees-desk", ".") if (Path(repo) / ".git").exists()
         and run("git", "-C", repo, "grep", "-qF", *[w for s in hidden for w in ("-e", s)],
                 *run("git", "-C", repo, "rev-list", "--all").stdout.decode().split()).returncode != 1]
check(1, "an unsigned image is refused, and no password lies in Git",
      door.returncode != 0 and b"signature" in door.stderr and not found)

# 5. The path
services = [r["name"] for r in gitea("/orgs/services/repos?limit=50") if not r["archived"]]
live = [s for s in services if thing("deployment", s, "-n", "services").get("status", {}).get("availableReplicas", 0) >= 1]
check(1, f"other teams use the path: {len(live)} of {len(services)} services run", len(live) == len(services) >= 1)

# 6. The eyes
rules = {r["name"]: r for g in page(PROMETHEUS, "/api/v1/rules").get("data", {}).get("groups", []) for r in g["rules"]}
wanted = {"BudgetBurning", "PageDown", "PaymentsFailing", "ReceiptsWaiting", "fees:budget:left"}
down = [labels.get("job") for labels, _ in query("up == 0")]
left = query("fees:budget:left")
watch = query('ALERTS{alertname="Watchdog",alertstate="firing"}')
check(1, f"watched: {len(wanted & set(rules))} of {len(wanted)} rules, {len(down)} targets down, "
         + (f"budget left {left[0][1] * 100:.0f} %" if left and left[0][1] > 0 else "budget used up or unknown"),
      wanted <= set(rules) and not down and bool(watch) and bool(left)
      and thing("deployment", "mail", "-n", "monitoring").get("status", {}).get("availableReplicas") == 1)

# 7. The memory
found = json.loads(restic("snapshots", "--json").stdout or b"[]")
latest = max(found, key=lambda s: when(s["time"]), default=None)
older = max((s for s in found if when(s["time"]) < built.get("begin", 0)), key=lambda s: when(s["time"]), default=None)
living = set(payments("kubectl", "--context", "kind-devops", "-n", "fees", "exec", "db-0", "--"))
now, then = opened(latest) if latest else set(), opened(older) if older else set()
check(1, f"backup: {len(now)} payments, {(time.time() - when(latest['time'])) / 60:.0f} min old. Before the last "
         f"rebuild, {len(then & living)} of {len(then)} live" if latest else "there is no backup",
      bool(now) and time.time() - when(latest["time"]) < 900 and bool(then) and then <= living)

# 8. The surprises
bad = [read(f) for f in sorted(Path("surprises").glob("*.toml"))]
over = [s for s in bad if s.get("end")]
check(1, "surprises repaired: " + (", ".join(f"{(s['end'] - s['begin']) / 60:.0f} min" for s in over) or "none"),
      len(over) == len(bad) and len({base64.b64decode(s["kind"])[:1] for s in over}) >= 3)

# 9. and 10. The papers
review = re.split(r"^## (?=Surprise)", words("docs/review.md"), flags=re.M)[1:]
long_enough = [p for p in review if len(p.split()) >= 40]
check(1, f"docs/review.md speaks of {len(long_enough)} surprises", len(long_enough) >= max(3, len(over)))
design = words("docs/design.md")
adr = [f.name for f in Path("docs/decisions").glob("*.md") if not f.name.startswith("0000")
       and all(f"## {h}" in f.read_text() for h in ("Context", "Decision", "Consequences")) and len(f.read_text().split()) >= 60]
cost = read("docs/cost.toml")
lines = cost.get("lines", {})
sums = bool(lines) and abs(sum(lines.values()) - cost.get("total", 0)) < 0.01 and cost["total"] > 0 and bool(cost.get("source"))
each = cost.get("total", 0) / max(cost.get("payments_each_month", 1), 1)
check(1, f"design: {len(design.split())} words; {len(adr)} decisions; ${cost.get('total', 0):.2f} a month, ${each:.4f} a payment",
      len(design.split()) >= 250 and "(your name)" not in design and not re.search(r"^\((For|Who|From|People|Honestly)", design, re.M)
      and len(adr) >= 3 and sums)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
