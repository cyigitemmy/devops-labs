"""Called by check.sh. Starts registers of its own and watches your tool."""
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

import api

user, project = sys.argv[1], Path(sys.argv[2]).resolve()
work = Path(tempfile.mkdtemp())
tool = project / ".venv" / "bin" / "register-report"
score = 0


def problems_of(servers, limit=7):
    found = set()
    for s in servers:
        if not s["owner"]:
            found.add((s["name"], "no owner"))
        if not s["last_backup"]:
            found.add((s["name"], "never backed up"))
        elif (api.TODAY - datetime.date.fromisoformat(s["last_backup"])).days > limit:
            found.add((s["name"], "old backup"))
    return sorted(found)


def matches(report, name, limit=7):
    servers = api.servers_for(name)
    try:
        listed = [(p["server"], p["problem"]) for p in report["problems"]]
        return (report["register"], report["date"], report["servers"], listed) == (
            api.code_for(name), str(api.TODAY), len(servers), problems_of(servers, limit))
    except (KeyError, TypeError):
        return False


def run(*arguments, cwd=None, seconds=60, **environment):
    env = {k: v for k, v in os.environ.items() if not k.lower().endswith("_proxy")}
    env.pop("REGISTER_TOKEN", None)
    try:
        return subprocess.run([str(a) for a in arguments], cwd=cwd or work, text=True,
                              capture_output=True, timeout=seconds, stdin=subprocess.DEVNULL,
                              env={**env, **environment})
    except (subprocess.TimeoutExpired, OSError) as error:
        return subprocess.CompletedProcess(arguments, 99, "", str(error))


def use(name, token=None, max_age=7, timeout=5, **settings):
    """Run the tool against a new register; return result, requests, report."""
    server = api.make_server(name, quiet=True, **settings)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    folder = Path(tempfile.mkdtemp(dir=work))
    (folder / "s.yaml").write_text(
        f"register: {api.code_for(name)}\nurl: http://127.0.0.1:{server.server_port}\n"
        f"timeout: {timeout}\nmax_age_days: {max_age}\n")
    begin = time.monotonic()
    result = run(tool, "--settings", "s.yaml", "--output", "r.json", "-v", cwd=folder,
                 REGISTER_TOKEN=token or api.token_for(name))
    result.seconds = time.monotonic() - begin
    server.shutdown()
    try:
        report = json.loads((folder / "r.json").read_text())
    except (OSError, ValueError):
        report = None
    return result, server.seen, report


def check(points, text, passed):
    global score
    score += points if passed else 0
    print(f"PASS  [{points}]  {text}" if passed else f"FAIL  [0/{points}]  {text}")


def finish():
    print(f"Score {score}/10   {user}   {time.strftime('%F')}")
    shutil.rmtree(work)
    sys.exit(score != 10)


settings = project / "settings.yaml"
if not settings.exists() or f"register: {api.code_for(user)}\n" not in settings.read_text():
    print(f"{settings.name} is missing, or was made for a name other than {user}.")
    finish()
if not tool.exists():
    print("The command register-report is not installed in .venv.")
    finish()

try:
    own = json.loads((project / "report.json").read_text())
except (OSError, ValueError):
    own = None
check(1, "report.json describes your own register", matches(own, user))

name = f"another {time.time()}"
result, seen, report = use(name, slow=1, max_age=2)
check(2, "it is right for a register it has never seen", matches(report, name, 2))

pages = [(when, path) for when, path, _ in seen if "page=2" in path]
check(2, "after a 503 it waits, asks again, and gets every server",
      len(pages) == 2 and pages[1][0] - pages[0][0] >= 0.95
      and (report or {}).get("servers") == len(api.servers_for(name)))

secret = api.token_for(name)
check(1, "the token travels only in the Authorization header",
      bool(seen) and all(given == f"Bearer {secret}" and secret not in path
                         for _, path, given in seen)
      and secret not in result.stdout + result.stderr)

refused, asked, _ = use(name, token="rt_wrong")
silent, waited, _ = use(name, broken=True, timeout=1)
check(1, "a wrong token: one request, a message, exit status 3",
      len(asked) == 1 and refused.returncode == 3
      and bool(refused.stderr) and "Traceback" not in refused.stderr)
check(1, "a server that never answers: it gives up, with exit status 3",
      len(waited) >= 2 and silent.returncode == 3 and silent.seconds < 40
      and "Traceback" not in silent.stderr)

calm = api.servers_for
api.servers_for = lambda n: [{**s, "owner": "ada", "last_backup": str(api.TODAY)} for s in calm(n)]
healthy, _, _ = use(name, slow=0)
api.servers_for = calm
tests = run(project / ".venv/bin/python", "-m", "pytest", "-q", "-p", "no:cacheprovider",
            project / "tests", cwd=project)
passed = re.search(r"(\d+) passed", tests.stdout)
check(1, "exit status 1 with problems and 0 without; three or more tests pass",
      (result.returncode, healthy.returncode) == (1, 0) and tests.returncode == 0
      and passed is not None and int(passed[1]) >= 3)

own = run("git", "-C", project, "rev-parse", "--show-toplevel").stdout.strip() == str(project)
files = run("git", "-C", project, "ls-tree", "-r", "--name-only", "HEAD").stdout.split()
leaked = run("git", "-C", project, "log", "--all", "--format=%h", "-S", api.token_for(user)).stdout
check(1, "the project is committed, without .venv and without the token",
      own and "pyproject.toml" in files and any(f.startswith("tests/") for f in files)
      and not any(f == ".env" or f.startswith(".venv") for f in files) and not leaked)
finish()
