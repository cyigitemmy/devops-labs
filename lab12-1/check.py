"""Reads the namespace fees from the cluster kind-devops and judges it. It changes nothing."""
import base64
import json
import pathlib
import subprocess
import sys
import urllib.request

user, code, folder = sys.argv[1:4]
PAGE = "http://127.0.0.1:8000/"
score = 0


def cluster(*words):
    done = subprocess.run(["kubectl", "--context", "kind-devops", "-n", "fees", *words, "-o", "json"],
                          capture_output=True, text=True)
    if done.returncode:
        if "NotFound" in done.stderr:
            return {}
        sys.exit("The cluster did not answer: " + done.stderr.strip()[-300:])
    return json.loads(done.stdout)


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def page(address=PAGE):
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open(address, timeout=10) as answer:
            return answer.headers.get("X-Version", ""), answer.read().decode()
    except OSError:
        return "", ""


settings = cluster("get", "configmap", "fees").get("data", {})
if settings.get("SCHOOL_CODE") != code:
    print(f"There is no ConfigMap fees with the school code {code} in the namespace fees.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

PARTS = ["api", "db", "queue", "web", "worker"]
deployments = {d["metadata"]["name"]: d for d in cluster("get", "deployments")["items"]}
services = {s["metadata"]["name"]: s["spec"] for s in cluster("get", "services")["items"]}
plans = cluster("get", "replicasets", "-l", "app=web")["items"]
version, text = page()


def container(name):
    return deployments.get(name, {}).get("spec", {}).get("template", {}).get(
        "spec", {}).get("containers", [{}])[0]


def ready(name):
    d = deployments.get(name, {})
    return d.get("status", {}).get("availableReplicas", 0) >= max(1, d.get("spec", {}).get("replicas", 0))


def secret_kept():
    """The password comes from the Secret, and stands in no file of the learner."""
    value = base64.b64decode(cluster("get", "secret", "fees-db").get("data", {}).get("DB_PASSWORD", "")).decode()
    texts = [f.read_text(errors="ignore") for f in pathlib.Path(folder).glob("**/*") if f.is_file()]
    used = all("fees-db" in json.dumps(container(n)) and value not in json.dumps(container(n))
               for n in ("api", "db", "worker"))
    return len(value) >= 12 and bool(texts) and used and not any(
        value in t or base64.b64encode(value.encode()).decode() in t for t in texts)


def probed():
    return (all("readinessProbe" in container(n) for n in ("web", "api", "db", "queue"))
            and all("livenessProbe" in container(n) for n in ("web", "api"))
            and "httpGet" not in container("api").get("livenessProbe", {"httpGet": 1}))


def limited():
    return all(container(n).get("resources", {}).get("requests", {}).get("cpu")
               and container(n).get("resources", {}).get("requests", {}).get("memory")
               and container(n).get("resources", {}).get("limits", {}).get("memory") for n in PARTS)


def one_door():
    outside = [n for n, s in services.items() if s.get("type") != "ClusterIP"]
    return outside == ["web"] and services["web"]["ports"][0].get("nodePort") == 30080


def image(plan):
    return plan["spec"]["template"]["spec"]["containers"][0]["image"]


def updated():
    live = container("web").get("image", "")
    older = [p for p in plans if image(p) != live and p["spec"]["replicas"] == 0]
    return live.endswith("/fees-web:1.3.2") and version == "1.3.2" and any(
        image(p).endswith(":1.3.0") for p in older)


def undone():
    """A release with an image that does not exist was tried, and taken back."""
    return any(image(p).endswith(":9.9.9") and p["spec"]["replicas"] == 0 for p in plans)


check(1, "the page shows your school code, from the ConfigMap", code in text)
check(1, "the password comes from the Secret, and is in none of your files", secret_kept())
check(2, "all five parts are ready, and web has three pods",
      all(ready(n) for n in PARTS) and deployments["web"]["spec"]["replicas"] == 3)
check(1, "the probes ask the right questions", probed())
check(1, "every part asks for its share, and has a limit for memory", limited())
check(1, "web is the only door to the outside, at port 30080", one_door())
check(1, "a payment went through api, queue, worker and db", "RCT-" in text)
check(1, "version 1.3.2 is live, and 1.3.0 was there before", updated())
check(1, "tried: a release that could not start was taken back", undone())
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
