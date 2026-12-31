"""Compares the measurements of Prometheus with the cluster itself."""
import json
import sys

from ask import kube, page, query, run, thing, PROMETHEUS

user, code = sys.argv[1], sys.argv[2]
score = 0
if thing("configmap", "fees", "-n", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    sys.exit(f"The cluster has no Fees Desk of {user}.\nScore 0/10")
if not thing("statefulset", "prometheus-monitoring-kube-prometheus-prometheus", "-n", "monitoring"):
    sys.exit("There is no Prometheus in the namespace monitoring.\nScore 0/10")


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def pods(namespace):
    return [p for p in thing("pods", "-n", namespace).get("items", [])]


def ready(pod):
    return any(c["type"] == "Ready" and c["status"] == "True" for c in pod["status"].get("conditions", []))


stack = pods("monitoring")
version = [v["version"] for v, _ in query("prometheus_build_info")]
check(1, f"the stack runs: {sum(map(ready, stack))} of {len(stack)} pods, Prometheus {' '.join(version) or '?'}",
      len(stack) >= 7 and all(map(ready, stack)) and any(v.startswith("3.13.") for v in version))
targets = page(PROMETHEUS, "/api/v1/targets?state=active").get("data", {}).get("activeTargets", [])
down = sorted({t["scrapePool"].split("/")[-2] for t in targets if t["health"] == "down"})
check(2, f"every target answers: {len(targets)}" + (", but not " + ", ".join(down) if down else ""),
      len(targets) > 15 and not down)
values = run("helm", "--kube-context", "kind-devops", "get", "values", "monitoring", "-n", "monitoring", "-o", "json").stdout
secret = json.loads(values or "{}").get("grafana", {})
check(1, "no password of Grafana stands in your files",
      secret.get("admin", {}).get("existingSecret") == "grafana-admin" and "adminPassword" not in secret)
queue = query('redis_up{namespace="fees"}')
rules = {p["metadata"]["name"]: p["spec"] for p in thing("networkpolicies", "-n", "fees").get("items", [])}
closed = any(s.get("podSelector") == {} and not s.get("ingress") for s in rules.values())
wide = [n for n, s in rules.items() for i in s.get("ingress", []) if not i.get("from") and n != "web"]
check(2, "the queue is measured, and the network rules are as strict as before",
      bool(queue) and queue[0][1] == 1 and closed and not wide)

board = {}
for item in thing("configmaps", "-n", "monitoring", "-l", "grafana_dashboard=1").get("items", []):
    if "fees-pods.json" in item.get("data", {}):
        board = json.loads(item["data"]["fees-pods.json"])
answers = [query(p["targets"][0]["expr"]) if p["targets"][0]["expr"].strip() else [] for p in board.get("panels", [])]
answers += [[]] * (4 - len(answers))
names = {p["metadata"]["name"] for p in pods("fees")}
good = {p["metadata"]["name"] for p in pods("fees") if ready(p)}
by_pod = [{labels.get("pod"): number for labels, number in a} for a in answers]
fine = [{n for n, v in by_pod[0].items() if v == 1} >= good and bool(good),
        set(by_pod[1]) >= good and bool(good) and 0 < sum(by_pod[1].values()) < 8,
        set(by_pod[2]) >= good and bool(good) and all(0.01 < v < 1.1 for v in by_pod[2].values()),
        len(answers[3]) == 1 and 0 < answers[3][0][1] < 5000]
for text, ok in zip(("which pods are ready", "the processors", "the memory, compared with its limit",
                     "the commands of the queue"), fine):
    check(1, f"your dashboard shows {text}", ok)
if not names:
    print("(No pods in the namespace fees)")
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
