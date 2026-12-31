"""Asks Prometheus what it has measured in the last two hours, and reads the mailbox."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent / "lab17-1"))
from ask import PROMETHEUS, history, page, query, thing  # noqa: E402

user, code = sys.argv[1], sys.argv[2]
score = 0
if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")
paid = query('fees_payments_total{namespace="fees"}')
if not paid:
    sys.exit("Prometheus knows no payments yet.\nScore 0/10")


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def runs(name):
    d = thing("deployment", name, "-n", "fees")
    image = d["spec"]["template"]["spec"]["containers"][0]["image"] if d else ""
    return image.endswith(":1.4.0") and d["status"].get("availableReplicas", 0) == d["spec"]["replicas"] > 0


check(1, "version 1.4.0 of the API and of the worker runs", runs("api") and runs("worker"))
apis = thing("deployment", "api", "-n", "fees").get("status", {}).get("availableReplicas", 0)
given = query('fees_receipts_total{namespace="fees"}')
check(1, f"measured: payments by {len(paid)} APIs, and receipts by {len(given)} worker",
      len(paid) == apis and sum(v for _, v in paid) > 0 and len(given) == 1 and given[0][1] > 0)
board = {}
for item in thing("configmaps", "-n", "monitoring", "-l", "grafana_dashboard=1").get("items", []):
    if "fees-service.json" in item.get("data", {}):
        board = json.loads(item["data"]["fees-service.json"])
panels = [p["targets"][0]["expr"] for p in board.get("panels", [])]
check(1, "your dashboard shows requests, failures, times, waiting receipts",
      len(panels) >= 4 and all(p.strip() and query(p) for p in panels)
      and "histogram_quantile" in "".join(panels) and "5.." in "".join(panels))

groups = page(PROMETHEUS, "/api/v1/rules?type=alert").get("data", {}).get("groups", [])
rules = {r["name"]: r for g in groups for r in g["rules"]}
wanted = ["ReceiptsWaiting", "PageDown", "PaymentsFailing"]
mine = [rules[n] for n in wanted if n in rules]
check(1, f"alerts with patience, a level and advice: {len(mine)} of 3",
      len(mine) == 3 and all(r["health"] == "ok" and r["duration"] >= 30 and r["labels"].get("severity") == "critical"
                             and len(r["annotations"]) >= 2 for r in mine))
waiting = rules.get("ReceiptsWaiting", {}).get("query", "")
check(1, "ReceiptsWaiting does not ask the worker about itself", bool(waiting) and "fees_worker" not in waiting)

fired = sorted(t for _, line in history('ALERTS{alertname="ReceiptsWaiting",alertstate="firing"}') for t, _ in line)
away = {t for _, line in history('kube_deployment_status_replicas_available{namespace="fees",deployment="worker"} == 0')
        for t, _ in line}
now = {labels["alertname"] for labels, _ in query('ALERTS{alertstate="firing",severity="critical"}')}
check(2, "it has fired while the worker was away, and is quiet again",
      bool(set(fired) & away) and "ReceiptsWaiting" not in now)
mails = [m["Subject"] for m in page("mail:8025", "/api/v1/messages?limit=500").get("messages", [])]
about = [s for s in mails if "ReceiptsWaiting" in s]
check(2, f"the mailbox has both mails about it: {len(about)}",
      any("FIRING" in s for s in about) and any("RESOLVED" in s for s in about))
small = [s for s in mails if "critical" not in s]
probe = query("probe_success")
check(1, "the page opens, nothing critical burns, small alerts are quiet"
      + (": " + ", ".join(sorted(now)) if now else ""),
      bool(probe) and min(v for _, v in probe) == 1 and not now and not small)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
