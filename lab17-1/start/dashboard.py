#!/usr/bin/env python3
"""Makes a Grafana dashboard from a list of questions.

Usage: python3 dashboard.py panels.toml | kubectl apply -f -
Grafana finds the ConfigMap by its label, and shows it after about a minute.
"""
import json
import sys
import tomllib

with open(sys.argv[1], "rb") as file:
    plan = tomllib.load(file)

panels = []
for number, panel in enumerate(plan["panel"]):
    panels.append({
        "id": number + 1, "title": panel["title"], "type": "timeseries",
        "datasource": {"type": "prometheus", "uid": "prometheus"},
        "gridPos": {"x": number % 2 * 12, "y": number // 2 * 8, "w": 12, "h": 8},
        "fieldConfig": {"defaults": {"unit": panel["unit"], "min": 0},
                        "overrides": []},
        "targets": [{"refId": "A", "expr": panel["query"],
                     "legendFormat": panel.get("legend", panel["title"])}]})

dashboard = {"uid": plan["name"], "title": plan["title"], "panels": panels,
             "refresh": "30s", "time": {"from": "now-1h", "to": "now"},
             "schemaVersion": 41, "tags": ["fees-desk"]}
print(json.dumps({
    "apiVersion": "v1", "kind": "ConfigMap",
    "metadata": {"name": f"dashboard-{plan['name']}", "namespace": "monitoring",
                 "labels": {"grafana_dashboard": "1"}},
    "data": {f"{plan['name']}.json": json.dumps(dashboard, indent=2)}}))
