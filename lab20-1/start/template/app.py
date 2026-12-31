"""A small service. Change what is inside answer(), and add tests for it."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

NAME = "SERVICE_NAME"


def answer(path):
    """Gives the status and the content for one address."""
    if path == "/health":
        return 200, {"status": "ok"}
    if path == "/":
        return 200, {"service": NAME, "version": os.environ.get("VERSION", "dev")}
    return 404, {"error": "not found"}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        status, content = answer(self.path.split("?")[0])
        body = json.dumps(content).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        if self.path != "/health":
            super().log_message(*args)


if __name__ == "__main__":
    ThreadingHTTPServer(("", 8080), Handler).serve_forever()
