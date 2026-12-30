"""Reads the namespace fees from the cluster kind-devops and judges it. It changes nothing."""
import json
import subprocess
import sys
import urllib.error
import urllib.request

user, code = sys.argv[1:3]
score = 0


def kubectl(*words):
    return subprocess.run(["kubectl", "--context", "kind-devops", *words], capture_output=True, text=True)


def cluster(*words, space="fees"):
    done = kubectl("-n", space, *words, "-o", "json")
    if done.returncode:
        if "NotFound" in done.stderr or "doesn't have a resource type" in done.stderr:
            return {"items": []}
        sys.exit("The cluster did not answer: " + done.stderr.strip()[-300:])
    return json.loads(done.stdout)


def check(points, text, answer):
    global score
    score += points if answer else 0
    print(f"{'PASS' if answer else 'FAIL'}  [{points if answer else f'0/{points}'}]  {text}")


def ask(host, path="/"):
    """Asks the door for one host name: status, version and page."""
    question = urllib.request.Request(f"http://127.0.0.1:8000{path}", headers={"Host": host})
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open(question, timeout=10) as answer:
            return answer.status, answer.headers.get("X-Version", ""), answer.read().decode()
    except urllib.error.HTTPError as answer:
        return answer.code, answer.headers.get("X-Version", ""), ""
    except OSError:
        return 0, "", ""


def true(thing, name):
    return any(c["type"] == name and c["status"] == "True" for c in thing.get("status", {}).get("conditions", []))


if cluster("get", "configmap", "fees").get("data", {}).get("SCHOOL_CODE") != code:
    print(f"There is no ConfigMap fees with the school code {code} in the namespace fees.")
    print(f"Score 0/10   {user}")
    sys.exit(1)

db = cluster("get", "statefulset", "db")
claims = {c["metadata"]["name"]: c["status"].get("phase") for c in cluster("get", "pvc")["items"]}
gateway = cluster("get", "gateway.gateway.networking.k8s.io", "main")
services = cluster("get", "services")["items"]
fees = [ask("fees.localhost") for _ in range(8)]


def on_disk():
    return (db.get("status", {}).get("readyReplicas") == 1 and claims.get("data-db-0") == "Bound"
            and not any(d["metadata"]["name"] == "db" for d in cluster("get", "deployments")["items"]))


def survived():
    """The data are older than the pod, and there are payments in them."""
    query = ("SELECT count(*) FILTER (WHERE receipt IS NOT NULL) > 0 AND (SELECT modification FROM "
             "pg_stat_file('PG_VERSION')) < pg_postmaster_start_time() - interval '5 seconds' FROM payments")
    done = kubectl("-n", "fees", "exec", "db-0", "--", "psql", "-U", "fees", "-d", "fees", "-Atc", query)
    return done.stdout.strip() == "t"


def saved():
    jobs = cluster("get", "jobs")["items"]
    return claims.get("backups") == "Bound" and any(
        true(j, "Complete") and any(o["name"] == "backup" for o in j["metadata"].get("ownerReferences", []))
        for j in jobs)


def nightly():
    plan = cluster("get", "cronjob", "backup").get("spec", {})
    return plan.get("schedule") == "30 1 * * *" and plan.get("timeZone") == "Africa/Lagos" and not plan.get("suspend")


def one_door():
    ports = [p.get("nodePort") for s in services for p in s["spec"].get("ports", [])]
    outside = cluster("get", "services", space="envoy-gateway-system")["items"]
    door = [p.get("nodePort") for s in outside for p in s["spec"]["ports"] if p.get("nodePort")]
    return not any(ports) and door == [30080]


check(2, "the database is a StatefulSet with a disk of its own", on_disk())
check(1, "tried: the payments are older than the pod of the database", survived())
check(1, "a backup was made and has succeeded", saved())
check(1, "a backup is planned for every night, 01:30 in Lagos", nightly())
check(1, "the Gateway is accepted and works", true(gateway, "Accepted") and true(gateway, "Programmed"))
check(1, "the Gateway is the only door to the outside", one_door())
check(1, "fees.localhost shows your school, always with version 1.3.2",
      all(s == 200 and v == "1.3.2" and code in t for s, v, t in fees))
check(1, "next.localhost shows the next version", ask("next.localhost")[1] == "1.3.1")
check(1, "a name that nobody knows gets 404", ask(f"{user}.localhost")[0] == 404)
print(f"Score {score}/10   {user}")
sys.exit(score != 10)
