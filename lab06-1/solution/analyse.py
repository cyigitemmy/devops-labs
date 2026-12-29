#!/usr/bin/env python3
"""Summarises the log of a web server."""
import argparse
import json
import re
import sys
from collections import Counter

LINE = re.compile(
    r'(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+) [^"]+" (\d{3}) (\d+|-)')


def parse_line(line):
    """Return the useful parts of one line, or None if it is damaged."""
    match = LINE.fullmatch(line.strip())
    if match is None:
        return None
    address, time, method, path, status, size = match.groups()
    return {
        "address": address,
        "hour": time[12:14],
        "path": path.split("?")[0],
        "status": int(status),
    }


def summarise(lines, top=3):
    """Count what happened in all the lines together."""
    addresses = set()
    hours, paths = Counter(), Counter()
    requests = damaged = errors = 0
    for line in lines:
        entry = parse_line(line)
        if entry is None:
            damaged += 1
            continue
        requests += 1
        addresses.add(entry["address"])
        hours[entry["hour"]] += 1
        paths[entry["path"]] += 1
        if entry["status"] >= 500:
            errors += 1
    percent = round(100 * errors / requests, 1) if requests else 0.0
    return {
        "requests": requests,
        "damaged": damaged,
        "visitors": len(addresses),
        "server_errors": errors,
        "error_percent": percent,
        "busiest_hour": first(hours, 1)[0][0] if hours else None,
        "top_paths": first(paths, top),
    }


def first(counter, number):
    """The most frequent entries; equal ones in alphabetical order."""
    ordered = sorted(counter.items(), key=lambda pair: (-pair[1], pair[0]))
    return [list(pair) for pair in ordered[:number]]


def show(report):
    """Print the report for people."""
    print(f"Requests       {report['requests']:>6}")
    print(f"Damaged lines  {report['damaged']:>6}")
    print(f"Visitors       {report['visitors']:>6}")
    print(f"Server errors  {report['server_errors']:>6}"
          f"  ({report['error_percent']}%)")
    print(f"Busiest hour   {report['busiest_hour'] or '-':>6}")
    for path, count in report["top_paths"]:
        print(f"  {count:>5}  {path}")


def read_options(arguments=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", help="the log file")
    parser.add_argument("--top", type=int, default=3, metavar="N",
                        help="how many pages to list (default: 3)")
    parser.add_argument("--json", action="store_true",
                        help="print JSON for other programs")
    parser.add_argument("--max-errors", type=float, metavar="PERCENT",
                        help="exit with 1 if there are more server errors")
    return parser.parse_args(arguments)


def main():
    options = read_options()
    try:
        with open(options.file, encoding="utf-8", errors="replace") as log:
            report = summarise(log, options.top)
    except OSError as error:
        print(f"Cannot read the log: {error}", file=sys.stderr)
        return 2
    if options.json:
        print(json.dumps(report, indent=2))
    else:
        show(report)
    limit = options.max_errors
    if limit is not None and report["error_percent"] > limit:
        print(f"More than {limit}% server errors", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
