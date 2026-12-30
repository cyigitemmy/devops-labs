"""Compares the description in this folder with Docker. It changes nothing."""
import json
import re
import subprocess
import sys
import urllib.request
from datetime import datetime
from pathlib import Path

user, code = sys.argv[1:3]
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def docker(kind, name):
    done = run("docker", kind, "inspect", name)
    return json.loads(done.stdout)[0] if done.returncode == 0 else {}


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def stop(text):
    print(f"{text}\nScore 0/10   {user}")
    sys.exit(1)


def resources(module):
    yield from module.get("resources", [])
    for child in module.get("child_modules", []):
        yield from resources(child)


if not Path("terraform.tfstate").exists():
    stop("There is no terraform.tfstate here. Run this in the folder infra, after 'terraform apply'.")
shown = run("terraform", "show", "-json")
if shown.returncode:
    sys.exit("Terraform did not answer: " + shown.stderr.strip()[-400:])
known = list(resources(json.loads(shown.stdout).get("values", {}).get("root_module", {})))
schools = {}
for r in known:
    place = re.match(r'module\.school\["([a-z0-9-]+)"\]\.docker_container\.(\w+)$', r["address"])
    if place:
        schools.setdefault(place[1], {})[place[2]] = docker("container", r["values"]["name"])
first = schools.get("grammar", {}).get("web", {}).get("Config", {}).get("Env", [])
if f"SCHOOL_CODE={code}" not in first:
    stop(f"There is no school 'grammar' with the code {code} in this state and in Docker.")


def complete(school):
    return (set(school) == {"web", "api", "worker", "db", "queue"}
            and all(c.get("State", {}).get("Running") for c in school.values()))


def nothing_to_do():
    return run("terraform", "plan", "-input=false", "-lock=false", "-detailed-exitcode").returncode == 0


def answers(school):
    setting = dict(e.split("=", 1) for e in school["web"]["Config"]["Env"])
    try:
        port = school["web"]["NetworkSettings"]["Ports"]["8080/tcp"][0]["HostPort"]
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open(f"http://127.0.0.1:{port}/", timeout=10) as page:
            text = page.read().decode()
        return setting["SCHOOL_CODE"] in text and "RCT-" in text
    except (OSError, KeyError, IndexError, TypeError):
        return False


def closed(name, school):
    """Only the page has a door, and only on this machine. The back network has no way out."""
    for part, box in school.items():
        doors = [d for ports in box["NetworkSettings"]["Ports"].values() for d in ports or []]
        if (part == "web") != bool(doors) or any(d["HostIp"] != "127.0.0.1" for d in doors):
            return False
    return docker("network", f"{name}-back").get("Internal") is True and all(
        f"{name}-front" not in school[p]["NetworkSettings"]["Networks"] for p in ("db", "queue", "worker"))


def when(text):
    return datetime.fromisoformat(re.sub(r"\.\d+", "", text).replace("Z", "+00:00"))


def survived():
    """In at least one school, the container of the database is newer than its data."""
    for school in schools.values():
        data = run("docker", "exec", school["db"]["Name"].strip("/"), "stat", "-c", "%Y",
                   "/var/lib/postgresql/data/PG_VERSION").stdout.strip()
        if data and int(data) < when(school["db"]["Created"]).timestamp():
            return True
    return False


def protected():
    trial = run("terraform", "plan", "-destroy", "-input=false", "-lock=false", "-no-color")
    return trial.returncode == 1 and "prevent_destroy" in trial.stderr + trial.stdout


def pinned():
    lock = Path(".terraform.lock.hcl")
    text = "".join(p.read_text() for p in Path(".").glob("*.tf"))
    return (lock.exists() and re.search(r'kreuzwerker/docker"\s*{\s*version\s*=\s*"4\.', lock.read_text())
            and re.search(r"required_version\s*=", text))


def in_git():
    files = set(run("git", "ls-files").stdout.split())
    secret = [f for f in files if "tfstate" in f or f.endswith((".tfvars", ".tfplan")) or f.startswith(".terraform/")]
    return {"main.tf", "versions.tf", ".terraform.lock.hcl", "school/main.tf"} <= files and not secret


whole = len(schools) >= 2 and all(map(complete, schools.values()))
check(2, "two schools or more run, all from the one module 'school'", whole)
check(2, "the plan has nothing to do: description and reality agree", nothing_to_do())
check(1, "each page shows its own code, and a payment with a receipt",
      whole and all(map(answers, schools.values())))
check(1, "only the pages have a door, and only on this machine",
      whole and all(closed(n, s) for n, s in schools.items()))
check(1, "tried: a database has got a new container, and kept its data", whole and survived())
check(1, "Terraform refuses to destroy the data", protected())
check(1, "the versions of Terraform and of the provider are fixed", pinned())
check(1, "the description is in Git, and no state and no password", in_git())
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
