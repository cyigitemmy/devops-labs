"""Reads the logs of the builds, the newest commit of main, and the signatures."""
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
from base64 import b64encode
from pathlib import Path

user = sys.argv[1]
score = 0
word = Path("secrets/admin_password")
if not word.is_file():
    sys.exit("Run this in the folder ci.\nScore 0/10")
password = word.read_text().strip()


def ask(address, name="admin"):
    request = urllib.request.Request(address, headers={
        "Authorization": "Basic " + b64encode(f"{name}:{password}".encode()).decode()})
    try:
        with urllib.request.urlopen(request, timeout=20) as answer:
            return answer.read().decode(errors="replace")
    except OSError:
        return ""


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


gitea = f"http://gitea:3000/api/v1/repos/{user}/fees-desk"
if not ask(gitea, user):
    sys.exit(f"Gitea does not answer, or has no repository {user}/fees-desk.\nScore 0/10")
raw = {name: ask(f"{gitea}/raw/{name}?ref=main", user)
       for name in ("Jenkinsfile", "scripts/guard.sh", "cosign.pub")}
if "TODO" in raw["scripts/guard.sh"] or not raw["scripts/guard.sh"]:
    sys.exit("The branch main has no guards yet.\nScore 0/10")

stages = re.findall(r"stage\('([^']+)'\)", raw["Jenkinsfile"])
where = {name: stages.index(name) for name in stages}
build = where.get("Build images", 99)
check(1, "main looks for secrets and weak libraries before it builds anything",
      where.get("Secrets", 99) < build < 99 and where.get("Libraries", 99) < build)

jobs = json.loads(ask("http://jenkins:8088/job/fees/api/json?tree=jobs[name,builds[number,result]]") or '{"jobs": []}')["jobs"]
red = {"secret": False, "library": False}
for job in jobs:
    green = [b["number"] for b in job["builds"] if b["result"] == "SUCCESS"]
    for b in job["builds"]:
        if job["name"].startswith("PR-") and b["result"] == "FAILURE" and green and max(green) > b["number"]:
            log = ask(f"http://jenkins:8088/job/fees/job/{job['name']}/{b['number']}/consoleText")
            red["secret"] |= bool(re.search(r"leaks found: \d", log))
            red["library"] |= bool(re.search(r"PyYAML.*CVE-", log))
check(2, "a request with a secret was stopped, and passed later", red["secret"])
check(2, "a request with a weak library was stopped, and passed later", red["library"])

with tempfile.TemporaryDirectory(dir=Path.home()) as folder:
    clone = run("git", "-c", f"http.extraHeader=Authorization: Basic {b64encode(f'{user}:{password}'.encode()).decode()}",
                "clone", "-q", f"http://gitea:3000/{user}/fees-desk.git", f"{folder}/p")
    guard = f"{folder}/p/scripts/guard.sh"
    clean = clone.returncode == 0 and run("bash", guard, "secrets")
    check(1, "the whole history is free of secrets", clean and clean.returncode == 0)
    pom = (Path(folder) / "p/api/pom.xml").read_text() if clone.returncode == 0 else ""
    driver = re.search(r"<artifactId>postgresql</artifactId>\s*<version>([\d.]+)", pom)
    number = tuple(int(n) for n in driver[1].split(".")) if driver else (0,)
    libraries = run("bash", guard, "libraries") if clone.returncode == 0 else None
    check(1, f"no serious weakness in our libraries (PostgreSQL driver {driver[1] if driver else '?'})",
          libraries is not None and libraries.returncode == 0 and number >= (42, 7, 12))
    newest = run("git", "-C", f"{folder}/p", "tag", "--points-at", "origin/main", "v*").stdout.strip().lstrip("v")
    Path(folder, "cosign.pub").write_text(raw["cosign.pub"])

    def cosign(*words):
        return run("docker", "run", "--rm", "--network", "host", "--volume", f"{folder}:/w:ro", "--workdir", "/w",
                   "ghcr.io/sigstore/cosign/cosign:v3.1.7", *words, "--key", "cosign.pub", "--rekor-threshold=0")

    Path(folder).chmod(0o755)
    images = [f"localhost:5000/fees-{part}:{newest}" for part in ("web", "api", "worker")] if newest else []
    signed = [i for i in images if cosign("verify", i).returncode == 0]
    listed = [i for i in images if '"payload"' in cosign("verify-attestation", "--type", "cyclonedx", i).stdout]
    check(2, f"release {newest or '?'}: {len(signed)} of 3 images are signed, {len(listed)} have a list of contents",
          len(signed) == 3 and len(listed) == 3)
    history = run("git", "-C", f"{folder}/p", "log", "-p", "--all").stdout if clone.returncode == 0 else ""
    private = Path("secrets/cosign_password").read_text().strip() if Path("secrets/cosign_password").is_file() else ""
    check(1, "the private key is in Jenkins, and not in the project",
          bool(private) and bool(history) and private not in history and "ENCRYPTED SIGSTORE PRIVATE KEY" not in history
          and "cosign-key" in raw["Jenkinsfile"])
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
