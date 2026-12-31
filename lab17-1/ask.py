"""Questions to the cluster and to Prometheus, for the checkers. They change nothing."""
import json
import subprocess
import time
from urllib.parse import quote

PROMETHEUS = "monitoring-kube-prometheus-prometheus:9090"


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def kube(*words):
    return run("kubectl", "--context", "kind-devops", *words)


def thing(*words):
    """One object or list of the cluster, as a dictionary. Empty, if it is not there."""
    done = kube("get", *words, "-o", "json")
    return json.loads(done.stdout) if done.returncode == 0 else {}


def page(service, path):
    done = kube("get", "--raw", f"/api/v1/namespaces/monitoring/services/{service}/proxy{path}")
    try:
        return json.loads(done.stdout)
    except ValueError:
        return {}


def query(question):
    """The answer of Prometheus: a list of (labels, number)."""
    data = page(PROMETHEUS, "/api/v1/query?query=" + quote(question)).get("data", {})
    return [(r["metric"], float(r["value"][1])) for r in data.get("result", [])]


def history(question, minutes=120, step=15):
    """All values of the last two hours: a list of (labels, [(time, number), …])."""
    now = int(time.time()) // step * step      # so that two histories have the same times
    data = page(PROMETHEUS, f"/api/v1/query_range?query={quote(question)}"
                            f"&start={now - minutes * 60}&end={now}&step={step}").get("data", {})
    return [(r["metric"], [(float(t), float(v)) for t, v in r["values"]]) for r in data.get("result", [])]
