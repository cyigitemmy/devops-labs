"""One right answer to Laboratory 3.1: largest subnets first, side by side.
Usage: plan.py <folder>
"""
import csv
import ipaddress
import re
import sys
from pathlib import Path

folder = Path(sys.argv[1])
text = (folder / "answers.txt").read_text()
network = ipaddress.ip_network(re.search(r"network is (\S+)", text)[1])
routes = {"web": "internet-gateway", "app": "nat-gateway", "data": "none"}
needs = [(r["subnet"], int(r["machines"]))
         for r in csv.DictReader(open(folder / "needs.csv"))]
address, plan = int(network.network_address), {}
for name, machines in sorted(needs, key=lambda n: -n[1]):
    prefix = 32 - (machines + 5 - 1).bit_length()
    plan[name] = ipaddress.ip_network((address, prefix))
    address += plan[name].num_addresses
lines = [f"{n},{plan[n]},{routes[n.split('-')[0]]}" for n, _ in needs]
(folder / "plan.csv").write_text("subnet,cidr,default_route\n" + "\n".join(lines) + "\n")
a, b = re.search(r"Are (\S+) and (\S+) in", text).groups()
same = ipaddress.ip_address(b) in ipaddress.ip_network(f"{a}/26", strict=False)
values = {"addresses_in_network": network.num_addresses,
          "last_address": network[-1], "same_subnet": "yes" if same else "no"}
for key, value in values.items():
    text = text.replace(f"{key}=", f"{key}={value}")
(folder / "answers.txt").write_text(text)
