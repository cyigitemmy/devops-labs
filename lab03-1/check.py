"""Laboratory 3.1: makes the task (--make) and checks the plan.
Any plan that meets the needs is accepted; there is more than one right answer.
"""
import csv
import datetime
import ipaddress
import sys
import zlib
from pathlib import Path

RESERVED = 5  # addresses that AWS keeps in every subnet
ROUTES = {"web": "internet-gateway", "app": "nat-gateway", "data": "none"}

user, folder = sys.argv[1], Path(sys.argv[-1])
seed = zlib.crc32(user.encode())
network = ipaddress.ip_network(f"10.{seed % 200 + 20}.{seed // 200 % 16 * 16}.0/20")
hosts = {"web": 64 + seed // 7 % 56, "app": 260 + seed // 11 % 230,
         "data": 12 + seed // 13 % 15}
needs = {f"{tier}-{zone}": hosts[tier] for tier in hosts for zone in "ab"}
first = network.network_address + 256 * (seed % 9 + 2) + 40 + seed % 20
second = first + (64 if seed % 2 else 0) + 3
answers = {"addresses_in_network": "4096", "last_address": str(network[-1]),
           "same_subnet": "no" if seed % 2 else "yes"}

if sys.argv[2] == "--make":
    (folder / "needs.csv").write_text(
        "subnet,machines\n" + "".join(f"{n},{m}\n" for n, m in needs.items()))
    (folder / "plan.csv").write_text(
        "subnet,cidr,default_route\n" + "".join(f"{n},,\n" for n in needs))
    (folder / "answers.txt").write_text(
        f"# Your network is {network}\n"
        "# 1. How many addresses does it hold? 2. What is its last address?\n"
        f"# 3. Are {first} and {second} in the same /26 subnet? (yes or no)\n"
        "addresses_in_network=\nlast_address=\nsame_subnet=\n")
    sys.exit()

score = 0


def check(points, text, passed, why=""):
    global score
    score += points if passed else 0
    mark = f"PASS  [{points}]" if passed else f"FAIL  [0/{points}]"
    print(f"{mark}  {text}" + (f": {why}" if why and not passed else ""))


plan, routes, problems = {}, {}, []
try:
    with open(folder / "plan.csv", newline="", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f, skipinitialspace=True):
            name = (row.get("subnet") or "").strip()
            routes[name] = (row.get("default_route") or "").strip().lower()
            try:
                plan[name] = ipaddress.ip_network((row.get("cidr") or "").strip())
            except ValueError as error:
                problems.append(f"{name}: {error}")
except OSError as error:
    sys.exit(f"Cannot read the plan: {error}")
outside = [n for n, s in plan.items() if s.version != 4 or not s.subnet_of(network)]
# A plan made for another network earns nothing
complete = not problems and set(plan) == set(needs) and len(outside) < 3
names = sorted(plan)
overlap = [f"{a} and {b}" for i, a in enumerate(names) for b in names[i + 1:]
           if plan[a].version == plan[b].version and plan[a].overlaps(plan[b])]
small = [n for n in needs if n in plan and plan[n].num_addresses - RESERVED < needs[n]]
large = [n for n in needs if n in plan
         and plan[n].num_addresses // 2 - RESERVED >= needs[n]]
wrong = [n for n in needs if routes.get(n) != ROUTES[n.split("-")[0]]]
given = {}
if (folder / "answers.txt").exists():
    for line in (folder / "answers.txt").read_text(encoding="utf-8-sig").splitlines():
        key, _, value = line.partition("=")
        given[key.strip()] = value.strip().lower()

check(2, f"six valid subnets inside {network}", complete and not outside,
      "; ".join(problems[:1] or outside[:1] or ["a subnet is missing"]))
check(2, "no two subnets overlap", complete and not overlap, "; ".join(overlap[:1]))
check(2, "every subnet is large enough", complete and not small, ", ".join(small))
check(1, "no subnet is larger than it needs to be", complete and not large,
      ", ".join(large))
check(2, "each default route fits its purpose", complete and not wrong,
      ", ".join(wrong))
check(1, "the three questions are right",
      all(given.get(k) == v for k, v in answers.items()))
print(f"Score {score}/10   {user}   {datetime.date.today()}")
sys.exit(score != 10)
