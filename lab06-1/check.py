"""Called by check.sh. Runs your program with several logs and compares."""
import json
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from pathlib import Path

from make_log import make_log

user, project = sys.argv[1], Path(sys.argv[2]).resolve()
work = Path(tempfile.mkdtemp())
program = project / "analyse.py"
venv = project / ".venv" / "bin" / "python"
python = str(venv) if venv.exists() else sys.executable
score = 0


def expected(data, top=3):
    """The right answer, worked out in a different way from the book's."""
    shape = re.compile(r'(\S+) \S+ \S+ \[[^\]:]+:(\d\d)[^\]]*\] "\S+ ([^\s?]+)\S* [^"]+" (\d{3}) (?:\d+|-)')
    text = data.decode("utf-8", "replace")
    found = [shape.fullmatch(line.strip()) for line in text.split("\n")[:-1]]
    good = [m.groups() for m in found if m]
    bad = sum(1 for g in good if g[3][0] >= "5")
    order = lambda c: sorted(c.items(), key=lambda p: (-p[1], p[0]))
    return {
        "requests": len(good), "damaged": len(found) - len(good),
        "visitors": len({g[0] for g in good}), "server_errors": bad,
        "error_percent": round(100 * bad / len(good), 1) if good else 0.0,
        "busiest_hour": order(Counter(g[1] for g in good))[0][0] if good else None,
        "top_paths": [list(p) for p in order(Counter(g[2] for g in good))[:top]]}


def run(*arguments, cwd=None, seconds=60):
    try:
        return subprocess.run([str(a) for a in arguments], cwd=cwd or work, text=True,
                              capture_output=True, timeout=seconds, stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(arguments, 99, "", "timeout")


def report(log, *options):
    try:
        return json.loads(run(python, program, log, "--json", *options).stdout)
    except ValueError:
        return None


def check(points, text, passed):
    global score
    score += points if passed else 0
    print(f"PASS  [{points}]  {text}" if passed else f"FAIL  [0/{points}]  {text}")


def finish():
    print(f"Score {score}/10   {user}   {time.strftime('%F')}")
    shutil.rmtree(work)
    sys.exit(score != 10)


mine = make_log(user)
if not (project / "access.log").exists() or (project / "access.log").read_bytes() != mine:
    print(f"access.log is missing, was changed, or was made for a name other than {user}.")
    finish()

other_data = make_log(f"other {user} {time.time()}", 300)
(work / "other.log").write_bytes(other_data)
(work / "empty.log").write_bytes(b"")
right = expected(mine)
check(2, "the report for your own log is right", report(project / "access.log") == right)
check(2, "it is right for a log it has never seen, and an empty one",
      report("other.log", "--top", "5") == expected(other_data, 5)
      and (report("empty.log") or {}).get("requests") == 0)

plain = run(python, program, project / "access.log")
words = re.findall(r"[\w./]+", plain.stdout)
check(1, "without --json, people can read it",
      plain.returncode == 0 and "{" not in plain.stdout
      and all(str(right[k]) in words for k in ("requests", "damaged", "server_errors")))

missing = run(python, program, "no-such-file.log")
check(1, "a missing file gives a message and exit status 2",
      missing.returncode == 2 and "no-such-file.log" in missing.stderr
      and "Traceback" not in missing.stderr and "usage:" not in missing.stderr)

share = right["error_percent"]
codes = [run(python, program, project / "access.log", "--max-errors", limit).returncode
         for limit in (share - 0.1, share, share + 5)]
check(1, "--max-errors decides the exit status", codes == [1, 0, 0])


def tests_pass(change=""):
    """Copy the project, change the program if wanted, and run its tests."""
    copy = Path(tempfile.mkdtemp(dir=work))
    if not program.exists() or not (project / "tests").is_dir():
        return False, 0
    shutil.copytree(project / "tests", copy / "tests",
                    ignore=shutil.ignore_patterns("__pycache__"))
    for name in ("sample.log", "access.log"):
        if (project / name).exists():
            shutil.copy(project / name, copy)
    code = program.read_text(encoding="utf-8")
    code = code.replace("\nif __name__", f"\n{change}\n\nif __name__", 1)
    (copy / "analyse.py").write_text(code, encoding="utf-8")
    result = run(python, "-m", "pytest", "-q", "-p", "no:cacheprovider", cwd=copy)
    passed = re.search(r"(\d+) passed", result.stdout)
    return result.returncode == 0, int(passed[1]) if passed else 0


fault_1 = """_parse = parse_line
def parse_line(line):
    entry = _parse(line)
    return entry and {**entry, "status": 200}"""
fault_2 = """_summarise = summarise
def summarise(*a, **k):
    return {**_summarise(*a, **k), "damaged": 0}"""
good, number = tests_pass()
check(1, "your tests pass, and there are at least four", good and number >= 4)
check(1, "your tests notice when the program is broken",
      good and not tests_pass(fault_1)[0] and not tests_pass(fault_2)[0])

own = run("git", "-C", project, "rev-parse", "--show-toplevel").stdout.strip() == str(project)
files = run("git", "-C", project, "ls-tree", "-r", "--name-only", "HEAD").stdout.split()
check(1, "the program and tests are committed, without .venv",
      own and "analyse.py" in files and any(f.startswith("tests/test_") for f in files)
      and not any(f.startswith(".venv") or "__pycache__" in f for f in files))
finish()
