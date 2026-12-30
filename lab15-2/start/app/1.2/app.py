"""Noticeboard: a small web service. It needs only Python's own library."""
import hmac
import html
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

VERSION = "1.2"
TITLE = "School Notices and Dates"
NOTICES = Path("/srv/noticeboard")
CODE = os.environ["SCHOOL_CODE"]
TERM = os.environ["TERM_BEGINS"]        # the servers do not have this value
PORT = int(os.environ["PORT"])
VISITS = Path(os.environ["STATE_DIRECTORY"]) / "visits"
TOKEN = Path(os.environ["CREDENTIALS_DIRECTORY"], "staff-token").read_text().strip()


def notices():
    """Read every notice. This fails if the folder cannot be read."""
    names = sorted(n for n in os.listdir(NOTICES) if n.endswith(".txt"))
    return [(NOTICES / n).read_text(encoding="utf-8") for n in names]


def visits():
    return int(VISITS.read_text()) if VISITS.exists() else 0


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, text, kind="application/json"):
        body = text.encode()
        self.send_response(status)
        self.send_header("Content-Type", f"{kind}; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/":
            items = "".join(f"<li>{html.escape(n)}</li>\n" for n in notices())
            VISITS.write_text(str(visits() + 1))
            self.reply(200, f"<h1>{TITLE} ({CODE})</h1>\n<ul>\n{items}</ul>\n"
                            f"<p>The term begins on {TERM}. Version {VERSION}</p>\n", "text/html")
        elif self.path == "/health":
            try:
                state = {"status": "ok", "version": VERSION, "notices": len(notices())}
                self.reply(200, json.dumps(state) + "\n")
            except OSError as error:
                state = {"status": "failed", "version": VERSION, "error": str(error)}
                self.reply(503, json.dumps(state) + "\n")
        elif self.path == "/visits":
            given = self.headers.get("Authorization", "")
            if hmac.compare_digest(given.encode(), f"Bearer {TOKEN}".encode()):
                self.reply(200, json.dumps({"visits": visits()}) + "\n")
            else:
                self.reply(401, '{"error": "staff only"}\n')
        else:
            self.reply(404, '{"error": "not found"}\n')


print(f"noticeboard {VERSION} listening on port {PORT}", flush=True)
HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
