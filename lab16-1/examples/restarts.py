"""Containers in a Kubernetes cluster that restart again and again."""
import sys

from kubernetes import client, config

limit = int(sys.argv[1]) if len(sys.argv) > 1 else 3
config.load_kube_config()           # inside a pod: load_incluster_config()
core = client.CoreV1Api()
found = 0
for pod in core.list_pod_for_all_namespaces().items:
    for container in pod.status.container_statuses or []:
        if container.restart_count >= limit:
            found += 1
            now = container.state.waiting or container.state.terminated
            print(f"{pod.metadata.namespace}/{pod.metadata.name}: "
                  f"{container.restart_count} restarts, "
                  f"now {now.reason if now else 'running'}")
sys.exit(1 if found else 0)
