"""Three witnesses must agree: your rules, the raw counters, and the load tests."""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent / "lab17-1"))
from ask import PROMETHEUS, history, page, query, thing  # noqa: E402

COUNT = "fees_api_request_duration_seconds_count"
user, code = sys.argv[1], sys.argv[2]
score = 0
if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")
if not Path("reliability").is_dir():
    sys.exit("There is no folder reliability here. Run start.sh first.\nScore 0/10")


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def number(question, otherwise=None):
    answer = query(question)
    return answer[0][1] if answer and answer[0][1] == answer[0][1] else otherwise


groups = page(PROMETHEUS, "/api/v1/rules").get("data", {}).get("groups", [])
rules = {r["name"]: r for g in groups for r in g["rules"]}
names = ["fees:failed:ratio1m", "fees:failed:ratio5m", "fees:failed:ratio1h", "fees:budget:left"]
good = [n for n in names if n in rules and rules[n]["health"] == "ok" and query(n)]
check(1, f"your rules measure the target: {len(good)} of 4", len(good) == 4)

# Our own count, from the raw numbers
every = number(f"sum(increase({COUNT}[1h]))", 0)
failed = number(f'sum(increase({COUNT}{{status=~"5.."}}[1h]))', 0)
truth = failed / every if every else 0
said, left = number("fees:failed:ratio1h"), number("fees:budget:left")
close = said is not None and left is not None and abs(said - truth) < 0.002 + truth / 10
check(2, f"rule and counters agree: {failed:.0f} of {every:.0f} failed, "
         f"budget left {0 if left is None else left * 100:.0f} %",
      close and every > 60 and abs(left - (1 - said / 0.01)) < 0.3 + abs(left) / 10)

alert = rules.get("BudgetBurning", {})
asks = alert.get("query", "")
check(1, "BudgetBurning looks at two windows, is critical, and gives advice",
      "ratio5m" in asks and "ratio1m" in asks and " and " in asks
      and alert["labels"].get("severity") == "critical" and len(alert["annotations"]) >= 2)
fired = any(line for _, line in history('ALERTS{alertname="BudgetBurning",alertstate="firing"}', 240))
burns = query('ALERTS{alertname="BudgetBurning",alertstate="firing"}')
check(1, "it has fired in a rush, and is quiet now", fired and not burns)

# The load tests: k6 counts outside, Prometheus inside. Do they tell the same story?
rushes = []
for file in sorted(Path("reliability/reports").glob("*.json")):
    r = json.loads(file.read_text())
    span = r["ended"] - r["began"] + 45
    seen = number(f'sum(increase({COUNT}{{method="POST"}}[{span}s] @ {r["ended"] + 30}))', 0)
    if r["requests"] >= 100 and seen > r["requests"] * 0.7 and r["targets"]:
        rushes.append(r)
rushes.sort(key=lambda r: r["began"])
missed = [r for r in rushes if r["failed"] / r["requests"] > 0.01]
met = [r for r in rushes if r["met"] and r["failed"] / r["requests"] < 0.01
       and any(m["families"] <= r["families"] and m["began"] < r["began"] for m in missed)]
best = max(met, key=lambda r: r["families"], default=None)
text = (f": {best['families']} families, {best['failed']} failed" if best else
        f" ({len(rushes)} tests that Prometheus has seen, too)")
check(2, "the crowd that broke Fees Desk is now served" + text, best is not None)
check(1, "95 of 100 payments within five seconds, in that rush"
      + (f": {best['p95']} s" if best else ""), best is not None and best["p95"] <= 5)

pool = thing("deployment", "db-pool", "-n", "fees")
api = thing("deployment", "api", "-n", "fees")
env = {e["name"]: e.get("value") for e in api["spec"]["template"]["spec"]["containers"][0].get("env", [])}
own = {e["name"]: e.get("value") for e in pool["spec"]["template"]["spec"]["containers"][0].get("env", [])} if pool else {}
copies = pool.get("status", {}).get("availableReplicas", 0)
most = copies * int(own.get("DEFAULT_POOL_SIZE") or 20)
check(1, f"the API asks a pool: {copies} copies, together at most {most} connections",
      env.get("DB_HOST") == "db-pool" and copies >= 2 and most <= 60)

story = Path("reliability/postmortem.md").read_text() if Path("reliability/postmortem.md").exists() else ""
parts = re.split(r"^## .*$", story, flags=re.M)[1:]
written = [p for p in parts if len(p.split()) >= 12 and "(How many" not in p and "(Time by" not in p and "(Ask" not in p]
actions = [row for row in story.splitlines() if row.startswith("|") and row.count("|") >= 4
           and "---" not in row and "Until when" not in row and len(row) > 25]
check(1, f"your report has {len(written)} written parts of 5, and {len(actions)} changes",
      len(written) == 5 and len(actions) >= 2)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
