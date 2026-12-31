"""A backup is only good if it can be opened: so this checker opens it."""
import json
import os
import subprocess
import sys
import time
import tomllib
import uuid
from datetime import datetime, timezone
from pathlib import Path

user, code = sys.argv[1], sys.argv[2]
keys = Path(os.environ.get("GITOPS_KEYS", Path.home() / ".gitops-lab"))
score = 0


def run(*words, give=None):
    return subprocess.run(words, capture_output=True, input=give)


def kube(*words):
    return run("kubectl", "--context", "kind-devops", *words)


def thing(*words):
    done = kube("get", *words, "-o", "json")
    return json.loads(done.stdout) if done.returncode == 0 else {}


def secret(name):
    file = keys / name
    return file.read_text() if file.exists() else ""


def restic(*words):
    return run("docker", "run", "--rm", "--network", "kind", "--env", "RESTIC_PASSWORD=" + secret("backup_password"),
               "--env", f"RESTIC_REPOSITORY=rest:http://fees:{secret('store_password')}@backup.local:8000/fees",
               "restic/restic:0.20.0", "--no-lock", "--no-cache", *words)


def when(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()


def lines(sql, *way):
    done = run(*way, "psql", "-U", "fees", "-d", "fees", "-Atc", sql)
    return done.stdout.decode().split("\n")[:-1] if done.returncode == 0 else []


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")
if not Path("recovery").is_dir():
    sys.exit("There is no folder recovery here. Run start.sh first.\nScore 0/10")
LIST = "SELECT id || ' ' || md5(student || amount) FROM payments ORDER BY id"
living = lines(LIST, "kubectl", "--context", "kind-devops", "-n", "fees", "exec", "db-0", "--")

job = thing("cronjob", "backup", "-n", "fees")
mark = job.get("metadata", {}).get("annotations", {}).get("argocd.argoproj.io/tracking-id", "")
apps = thing("applications.argoproj.io", "-n", "argocd").get("items", [])
well = [a for a in apps if a["status"]["sync"]["status"] == "Synced" and a["status"]["health"]["status"] == "Healthy"]
check(1, f"the backup comes from Git: {len(well)} of {len(apps)} applications are in order",
      bool(mark) and len(apps) >= 6 and len(well) == len(apps))

# The newest backup, opened in a database of its own
found = json.loads(restic("snapshots", "--json").stdout or b"[]")
newest = max(found, key=lambda s: when(s["time"]), default=None)
age = (time.time() - when(newest["time"])) / 60 if newest else 0
saved = []
if newest:
    name = "check-" + uuid.uuid4().hex[:8]
    dump = restic("dump", newest["id"], "fees.dump").stdout
    run("docker", "run", "-d", "--rm", "--name", name, "--env", "POSTGRES_USER=fees", "--env", "POSTGRES_DB=fees",
        "--env", "POSTGRES_HOST_AUTH_METHOD=trust", "postgres:17-alpine")
    try:
        for _ in range(60):
            if run("docker", "exec", name, "pg_isready", "-h", "127.0.0.1", "-U", "fees").returncode == 0:
                break
            time.sleep(1)
        run("docker", "exec", "-i", name, "pg_restore", "-U", "fees", "-d", "fees", "--no-owner", give=dump)
        saved = lines(LIST, "docker", "exec", name)
    finally:
        run("docker", "rm", "-fv", name)
check(2, f"the newest backup can be opened: {len(saved)} of {len(living)} payments, {age:.0f} minutes old",
      bool(saved) and age < 15 and set(saved) <= set(living))

text = " ".join(str(w) for c in job.get("spec", {}).get("jobTemplate", {}).get("spec", {}).get("template", {})
                .get("spec", {}).get("containers", []) for w in c.get("command", []) + c.get("args", []))
check(1, "if pg_dump fails, the job fails, too", "--stdin-from-command" in text or "pipefail" in text)

# Whoever has the key of the cluster asks the store to delete a backup that does not exist
ask = run("docker", "run", "--rm", "--network", "kind", "postgres:17-alpine", "sh", "-c",
          "printf 'DELETE /fees/snapshots/%064d HTTP/1.0\\r\\nHost: backup.local\\r\\nAuthorization: Basic %s\\r\\n\\r\\n' 0 "
          f"\"$(printf '%s' 'fees:{secret('store_password')}' | base64 -w0)\" | nc -w 5 backup.local 8000 | head -1")
check(1, "with the key of the cluster, nobody can delete a backup", b" 403" in ask.stdout)

told = run("git", "grep", "-lF", "-e", secret("backup_password") or "-", "-e", secret("store_password") or "-",
           "-e", secret("database") or "-", *run("git", "rev-list", "--all").stdout.decode().split())
check(1, "no password lies in Git", bool(secret("backup_password")) and told.returncode == 1)


def read(name):
    try:
        return tomllib.loads(Path("recovery", name).read_text())
    except (OSError, tomllib.TOMLDecodeError):
        return {}


goals, drill = read("goals.toml"), read("drill.toml")
born = when(thing("namespace", "kube-system").get("metadata", {}).get("creationTimestamp", "1970-01-01T00:00:00Z"))
witness = Path("recovery/witness.txt")
old = witness.read_text().split("\n")[:-1] if witness.exists() else []
back = set(old) & set(living)
after = drill.get("begin", 0) + drill.get("seconds_away", 0)
check(2, f"after the fire, in a new cluster: {len(back)} of {len(old)} payments are back",
      bool(old) and len(back) == drill.get("payments_back") > 0 and drill["begin"] < born < after)
# The youngest backup that was there when the fire began
last = max((when(s["time"]) for s in found if when(s["time"]) < drill.get("begin", 0)), default=0)
gap = (drill.get("begin", 0) - last) / 60
away = drill.get("seconds_away", 0) / 60
check(1, f"goals and drill: lost {gap:.0f} minutes (goal {goals.get('rpo')}), away {away:.1f} (goal {goals.get('rto')})"
      if drill else "goals and drill: no drill yet",
      bool(drill) and 0 < gap <= goals.get("rpo", 0) <= 60 and 0 < away <= goals.get("rto", 0) <= 240)
check(1, "the store is healthy (restic check)", restic("check").returncode == 0)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
