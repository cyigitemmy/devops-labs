"""Reads the namespace fees and its Helm releases, and judges them. It changes nothing."""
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


def may(account, verb, thing, space="fees"):
    done = kubectl("auth", "can-i", verb, *thing.split(), f"--as=system:serviceaccount:fees:{account}", space=space)
    return done.stdout.strip() == "yes"


def reach(host, port):
    """Tries from a pod of the page whether a connection is possible."""
    program = (f"const s=require('net').connect({port},'{host}');s.setTimeout(4000);"
               "const end=t=>{console.log(t);process.exit()};"
               "s.on('connect',()=>end('open'));s.on('timeout',()=>end('closed'));s.on('error',()=>end('closed'))")
    return kubectl("exec", "deployment/web", "--", "node", "-e", program).stdout.strip()


if cluster("get", "configmap", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    print(f"There is no ConfigMap fees with the school code {code} in the namespace fees.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

releases = {r["name"]: r for r in helm("list")}
deployments = {d["metadata"]["name"]: d for d in cluster("get", "deployments")["items"]}
space = cluster("get", "namespace", "fees")["metadata"]["labels"]


def one_chart():
    return (set(releases) == programs and set(deployments) == programs
            and all(r["chart"].startswith("fees-service-") and r["status"] == "deployed" for r in releases.values())
            and all(d["metadata"].get("annotations", {}).get("meta.helm.sh/release-name") == n
                    for n, d in deployments.items()))


def healthy():
    for name, d in deployments.items():
        want, now = d["spec"].get("replicas", 0), d.get("status", {})
        image = d["spec"]["template"]["spec"]["containers"][0]["image"]
        if not want or now.get("availableReplicas") != want or now.get("updatedReplicas") != want:
            return False
        if name != "queue" and not image.endswith(":1.3.2"):
            return False
    return set(deployments) == programs


def taken_back():
    history = helm("history", "web")
    return any(a["status"] == "failed" and b["description"].startswith("Rollback to")
               for a, b in zip(history, history[1:]))


def restricted():
    """The label is there, and a pod that runs as root is refused (a dry run)."""
    trial = kubectl("run", "checker-trial", "--image=redis:8-alpine", "--dry-run=server")
    return space.get("pod-security.kubernetes.io/enforce") == "restricted" and "violates PodSecurity" in trial.stderr


def support():
    return (all(may("support", "get", t) for t in ("pods", "pods --subresource=log", "deployments.apps"))
            and not any(may("support", v, t) for v, t in (
                ("get", "secrets"), ("list", "secrets"), ("delete", "pods"), ("create", "pods --subresource=exec"),
                ("patch", "deployments.apps"), ("create", "pods")))
            and not may("support", "list", "pods", "kube-system"))


def deployer():
    return (all(may("deployer", v, t) for v in ("create", "patch", "watch") for t in ("deployments.apps", "services"))
            and not any(may("deployer", v, t) for v, t in (
                ("create", "rolebindings.rbac.authorization.k8s.io"), ("delete", "resourcequotas"),
                ("delete", "statefulsets.apps"), ("patch", "networkpolicies.networking.k8s.io")))
            and not may("deployer", "list", "secrets", "kube-system") and not may("deployer", "get", "nodes"))


def page():
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open("http://127.0.0.1:8000/", timeout=10) as answer:
            text = answer.read().decode()
            return code in text and "RCT-" in text
    except OSError:
        return False


quota = cluster("get", "resourcequotas")["items"]
limits = cluster("get", "limitranges")["items"]
check(2, "four releases from one chart, and nothing beside them", one_chart())
check(1, "every program runs completely, with version 1.3.2", healthy())
check(1, "Helm took back a release of web that failed", taken_back())
check(1, "tried: the namespace refuses a pod that runs as root", restricted())
check(1, "a quota and normal values for the namespace",
      bool(limits) and any("pods" in q["spec"]["hard"] and "limits.memory" in q["spec"]["hard"] for q in quota))
check(1, "support may look, and nothing else", support())
check(1, "deployer may release, and only that, and only here", deployer())
ways = [reach("api", 8081), reach("db", 5432), reach("queue", 6379)]
check(1, "tried: the page reaches the API, and not the database or queue",
      ways == ["open", "closed", "closed"])
if ways != ["open", "closed", "closed"]:
    print("      found: api {}, database {}, queue {}".format(*(w or "no answer" for w in ways)))
check(1, "the page shows your school and a payment with a receipt", page())
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
