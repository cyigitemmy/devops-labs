#!/usr/bin/env python3
"""The Server Register: a small web API for Laboratory 6.2.

It behaves like many real services: it wants a token, gives its data in pages,
is sometimes slow, and is sometimes unavailable for a moment.
Usage: python3 api.py <username>     (stop it with Ctrl+C)
"""
import datetime
import hashlib
import json
import random
import sys
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

TODAY = datetime.date(2026, 12, 29)
PER_PAGE = 10


def token_for(user):
    return "rt_" + hashlib.sha256(f"register {user}".encode()).hexdigest()[:24]


def code_for(user):
    return f"REG-{zlib.crc32(user.encode()) % 10000:04}"


def servers_for(user):
    pick = random.Random(f"servers {user}")
    result = []
    for number in range(1, pick.randrange(34, 49)):
        age = pick.choice([0, 1, 2, 3, 5, 7, 7, 8, 12, 20, None])
        result.append({
            "name": f"{pick.choice(['web', 'db', 'api', 'mail'])}-{number:02}",
            "environment": pick.choice(["production", "staging", "test"]),
            "owner": pick.choice(["ada", "musa", "funmi", "chidi", "bisi", None]),
            "last_backup": None if age is None else str(TODAY - datetime.timedelta(age)),
        })
    pick.shuffle(result)
    return result


class Handler(BaseHTTPRequestHandler):
    user, servers, slow, broken, quiet = "", [], 2, False, False

    def do_GET(self):
        url = urlsplit(self.path)
        given = self.headers.get("Authorization", "")
        self.server.seen.append((time.monotonic(), self.path, given))
        if self.broken:                       # used by the checker: never answers
            time.sleep(60)
            return
        if given != f"Bearer {token_for(self.user)}":
            return self.answer(401, {"error": "missing or wrong token"})
        if url.path != "/v1/servers":
            return self.answer(404, {"error": "no such address"})
        try:
            page = int(parse_qs(url.query).get("page", ["1"])[0])
        except ValueError:
            return self.answer(400, {"error": "page must be a number"})
        if page == 2 and not self.server.failed:
            self.server.failed = True         # unavailable, but only once
            return self.answer(503, {"error": "busy, try again"}, {"Retry-After": "1"})
        if page == 3:
            time.sleep(self.slow)
        start = (page - 1) * PER_PAGE
        more = start + PER_PAGE < len(self.servers)
        self.answer(200, {
            "register": code_for(self.user),
            "date": str(TODAY),
            "servers": self.servers[start:start + PER_PAGE],
            "next_page": page + 1 if more else None,
        })
        if not more:
            self.server.failed = False

    def answer(self, status, body, headers=None):
        data = json.dumps(body, indent=2).encode() + b"\n"
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, form, *values):
        if not self.quiet:
            print(f"{self.command} {self.path} -> {values[1]}", flush=True)


def make_server(user, port=0, **settings):
    handler = type("Handler", (Handler,), {"user": user, "servers": servers_for(user), **settings})
    server = ThreadingHTTPServer(("127.0.0.1", port), handler)
    server.daemon_threads = True
    server.seen, server.failed = [], False
    return server


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 api.py <username>")
    register = make_server(sys.argv[1], 8600)
    print("The Server Register listens on http://127.0.0.1:8600", flush=True)
    try:
        register.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
