"""Decides which servers need attention. No network, no files."""
from datetime import date


def find_problems(servers, today, max_age_days):
    """Return one entry for each problem, in alphabetical order."""
    problems = []
    for server in servers:
        if server["owner"] is None:
            problems.append((server["name"], "no owner"))
        if server["last_backup"] is None:
            problems.append((server["name"], "never backed up"))
        else:
            age = date.fromisoformat(today) - date.fromisoformat(
                server["last_backup"])
            if age.days > max_age_days:
                problems.append((server["name"], "old backup"))
    return [{"server": name, "problem": text}
            for name, text in sorted(problems)]
