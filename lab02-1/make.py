"""Laboratory 2.1: makes the evidence. The same username always gives the same files.
Usage: make.py <username> <folder>      creates the files
       make.py <username> --answers     prints the right answers (for the checker)
"""
import gzip
import os
import sys
import zlib
from collections import Counter

state = zlib.crc32(sys.argv[1].encode()) or 1


def pick(n):
    """A small number generator that behaves the same in every version of Python."""
    global state
    state = (state * 48271 + 11) % 2147483647
    return state % n


people = [f"10.0.{pick(4)}.{n}" for n in range(10, 34)]
busiest, worst = people[pick(24)], 8 + pick(9)
pages = ["/", "/results", "/fees", "/login", "/timetable", "/hostel/500"]


def day(date, lines):
    rows = []
    for _ in range(lines):
        hour = worst if pick(6) == 0 else 7 + pick(12)
        who = busiest if pick(7) == 0 else people[pick(24)]
        chance = pick(100)
        limit = 45 if hour == worst else 6
        status = 500 + pick(4) if chance < limit else 404 if chance > 93 else 200
        size = 500 if pick(30) == 0 else 300 + pick(9000)
        rows.append((hour, pick(60), pick(60), who, pages[pick(6)], status, size))
    rows.sort()
    return rows, "".join(
        f'{w} - - [{date}/Dec/2026:{h:02}:{m:02}:{s:02} +0100] "GET {p} HTTP/1.1" {c} {b}\n'
        for h, m, s, w, p, c, b in rows)


today, text = day("16", 1400 + pick(300))
yesterday, text1 = day("15", 900 + pick(300))
before, text2 = day("14", 700 + pick(300))
large, shared = f".cache/dump-{pick(900) + 100}.sql", f"uploads/{pick(900) + 100} photo.jpg"

if sys.argv[2] == "--answers":
    addresses = Counter(r[3] for r in today).most_common(2)
    hours = Counter(r[0] for r in today if r[5] >= 500).most_common(2)
    assert addresses[0][1] > addresses[1][1] and hours[0][1] > hours[1][1]
    print(f"requests={len(today)}")
    print(f"busiest_address={addresses[0][0]}")
    print(f"worst_hour={hours[0][0]:02}")
    print(f"bytes_sent={sum(r[6] for r in today if r[5] == 200)}")
    print(f"server_errors={sum(r[5] >= 500 for r in today + yesterday + before)}")
    print(f"largest_file={large}")
    print(f"open_file={shared}")
    sys.exit()

root = sys.argv[2]
for folder in ("logs", "etc", "uploads", ".cache"):
    os.makedirs(f"{root}/{folder}")
open(f"{root}/logs/access.log", "w").write(text)
open(f"{root}/logs/access.log.1", "w").write(text1)
# mtime=0: otherwise the file would differ each time it is made
with open(f"{root}/logs/access.log.2.gz", "wb") as f:
    f.write(gzip.compress(text2.encode(), mtime=0))
for n in range(100, 1000, 45):
    path = f"{root}/uploads/{n} notes.txt"
    open(path, "w").write("x" * (200 + pick(4000)))
    os.chmod(path, 0o644)
open(f"{root}/{large}", "w").write("-- old copy\n" * 260000)
open(f"{root}/{shared}", "w").write("y" * 5000)
os.chmod(f"{root}/{shared}", 0o666)
open(f"{root}/etc/portal.conf", "w").write("""\
# School portal. Moved from old-db to db1 in 2024.
site_name=School Portal
db_host=old-db.school.test
db_port=5432
report_db=old-db.school.test:5432/reports
backup_from=old-db.school.test
timeout=30
""")
