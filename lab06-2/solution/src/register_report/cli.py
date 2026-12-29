"""The command register-report."""
import argparse
import json
import logging
import os
import sys
from pathlib import Path

import requests
import yaml

from register_report.client import RegisterClient, RegisterError
from register_report.report import find_problems


def main():
    parser = argparse.ArgumentParser(
        description="Finds servers without an owner or a recent backup.")
    parser.add_argument("--settings", type=Path, default="settings.yaml")
    parser.add_argument("--output", type=Path, metavar="FILE",
                        help="also write the report as JSON")
    parser.add_argument("-v", "--verbose", action="store_true")
    options = parser.parse_args()
    logging.basicConfig(
        level=logging.INFO if options.verbose else logging.WARNING,
        format="%(asctime)s %(levelname)s %(message)s")

    token = os.environ.get("REGISTER_TOKEN")
    if not token:
        print("REGISTER_TOKEN is not set", file=sys.stderr)
        return 2
    try:
        settings = yaml.safe_load(options.settings.read_text(encoding="utf-8"))
        client = RegisterClient(
            settings["url"], token, timeout=settings["timeout"])
        max_age = settings["max_age_days"]
    except (OSError, yaml.YAMLError, KeyError, TypeError) as error:
        print(f"Problem in the settings: {error}", file=sys.stderr)
        return 2

    try:
        register, today, servers = client.servers()
    except (RegisterError, requests.RequestException) as error:
        print(f"The register did not answer: {error}", file=sys.stderr)
        return 3

    problems = find_problems(servers, today, max_age)
    for entry in problems:
        print(f"{entry['server']:<10} {entry['problem']}")
    print(f"{len(servers)} servers, {len(problems)} problems")
    if options.output:
        report = {"register": register, "date": today,
                  "servers": len(servers), "problems": problems}
        options.output.write_text(
            json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
