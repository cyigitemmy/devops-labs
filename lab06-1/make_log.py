"""Writes a web server log to standard output. The same name gives the same log."""
import random
import sys

PATHS = ["/", "/fees", "/results", "/login", "/timetable", "/library", "/news"]


def make_log(name, count=600):
    pick = random.Random(name)
    addresses = [f"102.89.{pick.randrange(256)}.{pick.randrange(1, 255)}" for _ in range(40)]
    weights = [pick.randrange(2, 12) for _ in PATHS]
    seconds, lines = 0, []
    for _ in range(count):
        seconds += pick.randrange(10, 190)
        hour, rest = divmod(6 * 3600 + seconds, 3600)
        time = f"{hour % 24:02}:{rest // 60:02}:{rest % 60:02}"
        path = pick.choices(PATHS, weights)[0]
        if pick.random() < 0.2:
            path += f"?id={pick.randrange(1000)}"
        status = pick.choices([200, 304, 404, 500, 503], [80, 8, 6, 4, 2])[0]
        line = (f'{pick.choice(addresses)} - - [{29 + hour // 24}/Dec/2026:{time} +0100] '
                f'"GET {path} HTTP/1.1" {status} {pick.randrange(200, 9000)}')
        damage = pick.random()
        if damage < 0.02:
            line = line[:pick.randrange(5, 60)]             # cut off
        elif damage < 0.03:
            line = line.replace("GET " + path + " HTTP/1.1", "-")  # no request
        elif damage < 0.04:
            line = "\udcff\udcfe" + line[:20]               # not text at all
        elif damage < 0.045:
            line = ""
        lines.append(line)
    return "\n".join(lines).encode("utf-8", "surrogateescape") + b"\n"


if __name__ == "__main__":
    sys.stdout.buffer.write(make_log(sys.argv[1]))
