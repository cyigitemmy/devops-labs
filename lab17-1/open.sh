#!/usr/bin/env bash
# Opens the pages of the monitoring on your machine, until you press Ctrl+C.
set -euo pipefail
k=(kubectl --context kind-devops --namespace monitoring)
trap 'kill $(jobs -p) 2>/dev/null' EXIT
way() {  # way <service> <port there> <port here> <name>
  "${k[@]}" get service "$1" >/dev/null 2>&1 || return 0
  "${k[@]}" port-forward "service/$1" "$3:$2" >/dev/null &
  echo "$4  http://127.0.0.1:$3"; }
way monitoring-kube-prometheus-prometheus 9090 9090 "Prometheus  "
way monitoring-kube-prometheus-alertmanager 9093 9093 "Alertmanager"
way monitoring-grafana 80 3001 "Grafana     "
way mail 8025 8025 "Mailbox     "
echo "Grafana: user admin, password $("${k[@]}" get secret grafana-admin \
  -o jsonpath='{.data.admin-password}' | base64 -d)"
wait
