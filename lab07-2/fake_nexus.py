"""Used only by the author's test where the real Nexus cannot be downloaded.
It imitates the few answers of Nexus that check.sh and configure.sh need."""
import base64
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote

ADMIN = sys.argv[2]
files, repos, roles, users = {}, {}, {}, {"admin": (ADMIN, None)}


class Fake(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def reply(self, code, body=b""):
        self.send_response(code)
        if code == 401:
            self.send_header("WWW-Authenticate", 'BASIC realm="Sonatype Nexus Repository Manager"')
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def who(self):
        kind, _, text = self.headers.get("Authorization", "").partition(" ")
        if kind != "Basic":
            return None
        name, _, password = base64.b64decode(text).decode().partition(":")
        return name if name in users and users[name][0] == password else None

    def handle_all(self):
        size = int(self.headers.get("Content-Length") or 0)
        if self.headers.get("Expect"):
            self.send_response_only(100)
            self.end_headers()
        body = self.rfile.read(size)
        path, name = unquote(self.path), self.who()
        if path == "/service/rest/v1/status":
            return self.reply(200)
        if name is None:
            return self.reply(401)
        if path.startswith("/service/rest/v1/"):
            if name != "admin":
                return self.reply(403)
            what = path.split("/v1/")[1]
            if self.command == "GET":
                return self.reply(200, b"[]")
            data = json.loads(body)
            store, key = ((repos, "name") if what.startswith("repositories/") else
                          (roles, "id") if what == "security/roles" else (users, "userId"))
            if data[key] in store:
                return self.reply(400, b'{"message": "already exists"}')
            store[data[key]] = ((data["password"], data["roles"][0]) if store is users else data)
            return self.reply(201)
        _, _, repo, rest = path.split("/", 3)
        form = "npm" if "npm" in repo else "maven2"
        action = "read" if self.command in ("GET", "HEAD") else "add"
        role = users[name][1]
        if role and f"nx-repository-view-{form}-{repo}-{action}" not in roles[role]["privileges"]:
            return self.reply(403)
        if action == "read":
            return self.reply(200, files[repo, rest]) if (repo, rest) in files else self.reply(404)
        once = repos[repo]["storage"]["writePolicy"] == "allow_once"
        if form == "npm":
            for file, part in json.loads(body)["_attachments"].items():
                rest = f"{rest.split('/-/')[0]}/-/{file.split('/')[-1]}"
                body = base64.b64decode(part["data"])
        if once and (repo, rest) in files and "maven-metadata" not in rest:
            return self.reply(409, b"cannot be updated as asset already exists and redeploy is not allowed")
        files[repo, rest] = body
        self.reply(201)

    do_GET = do_HEAD = do_PUT = do_POST = handle_all


ThreadingHTTPServer((sys.argv[3] if len(sys.argv) > 3 else "127.0.0.1", int(sys.argv[1])), Fake).serve_forever()
