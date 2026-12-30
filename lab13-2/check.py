"""Reads the scaling and the maintenance in the namespace fees. It changes nothing."""
import json
import subprocess
import sys
import urllib.request

user, code = sys.argv[1:3]
programs = {"web", "api", "worker", "queue"}
score = 0


def run(*words):
    return subprocess.run(words, capture_output=True, text=True)


def kubectl(*words, space="fees"):
    return run("kubectl", "--context", "kind-devops", "-n", space, *words)


def cluster(*words):
    done = kubectl(*words, "-o", "json")
    if done.returncode:
        if "NotFound" in done.stderr:
            return {"items": []}
        sys.exit("The cluster did not answer: " + done.stderr.strip()[-300:])
    return json.loads(done.stdout)


def helm(*words):
    done = run("helm", "--kube-context", "kind-devops", "-n", "fees", *words, "-o", "json")
    return json.loads(done.stdout or "[]") if done.returncode == 0 else []


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def page():
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open("http://127.0.0.1:8000/", timeout=10) as answer:
            text = answer.read().decode()
            return code in text and "RCT-" in text
    except OSError:
        return False


if cluster("get", "configmap", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    print(f"There is no ConfigMap fees with the school code {code} in the namespace fees.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

deployments = {d["metadata"]["name"]: d for d in cluster("get", "deployments")["items"]}
scaler = cluster("get", "hpa", "web")
rescaled = [e.get("message", "") for e in cluster("get", "events")["items"]
            if e.get("reason") == "SuccessfulRescale" and e["involvedObject"]["name"] == "web"]


def by_chart(thing):
    return thing.get("metadata", {}).get("annotations", {}).get("meta.helm.sh/release-name")


def measured():
    done = run("kubectl", "--context", "kind-devops", "get", "--raw", "/apis/metrics.k8s.io/v1beta1/namespaces/fees/pods")
    return done.returncode == 0 and len(json.loads(done.stdout)["items"]) >= 4


def scales():
    spec, status = scaler.get("spec", {}), scaler.get("status", {})
    known = any(m.get("resource", {}).get("current", {}).get("averageUtilization") is not None
                for m in status.get("currentMetrics") or [])
    return (by_chart(scaler) == "web" and known and spec["minReplicas"] == 2 and spec["maxReplicas"] == 6
            and spec["metrics"][0]["resource"]["target"].get("averageUtilization") == 60)


def budgets():
    found = {b["metadata"]["name"]: b for b in cluster("get", "pdb")["items"] if by_chart(b)}
    return all(found[n]["spec"].get("minAvailable") == 1 and found[n]["status"]["currentHealthy"] >= 2
               for n in ("web", "api")) if {"web", "api"} <= set(found) else False


def names():
    """The DNS pods of the cluster have a budget, and one of them may leave."""
    pods = cluster("get", "pods", "-A", "-l", "k8s-app=kube-dns")["items"]
    found = [b for b in cluster("get", "pdb", "-A")["items"] if b["metadata"]["namespace"] == "kube-system"
             and b["spec"].get("selector", {}).get("matchLabels") == {"k8s-app": "kube-dns"}]
    return len(pods) >= 2 and any(b["status"]["currentHealthy"] >= b["status"]["desiredHealthy"] >= 1 for b in found)


def emptied():
    """One worker is closed, and only the pods that belong to every node are on it."""
    closed = [n["metadata"]["name"] for n in cluster("get", "nodes")["items"] if n["spec"].get("unschedulable")]
    if len(closed) != 1 or closed[0].endswith("control-plane"):
        return False
    pods = cluster("get", "pods", "-A", "--field-selector", f"spec.nodeName={closed[0]}")["items"]
    return all(p["metadata"].get("ownerReferences", [{}])[0].get("kind") == "DaemonSet" for p in pods)


def healthy():
    def runs(d):
        want = d["spec"].get("replicas", 0)
        return want and d.get("status", {}).get("availableReplicas") == want
    return set(deployments) == programs and all(map(runs, deployments.values()))


def protected():
    """The rules of Laboratory 13.1 are still in force."""
    space = cluster("get", "namespace", "fees")["metadata"]["labels"]
    policies = cluster("get", "networkpolicies")["items"]
    closed = any(not p["spec"]["podSelector"] and not p["spec"].get("ingress") for p in policies)
    return (space.get("pod-security.kubernetes.io/enforce") == "restricted" and closed
            and bool(cluster("get", "resourcequotas")["items"]))


check(1, "the cluster measures its pods", measured())
check(2, "the page has an autoscaler of the chart: 2 to 6 pods, 60 % CPU", scales())
check(1, "tried in the last hour: more pods under load", any("above target" in m for m in rescaled))
check(1, "tried in the last hour: fewer pods afterwards", any("below target" in m for m in rescaled))
check(1, "web and api keep one pod during maintenance, and have two", budgets())
check(1, "the DNS of the cluster keeps one pod, too", names())
check(1, "one worker is closed and empty", emptied())
check(1, "every program runs, and the page shows a payment", healthy() and page())
check(1, "the rules of Laboratory 13.1 are still in force", protected())
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
