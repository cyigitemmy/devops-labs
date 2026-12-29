"""Clinic: a very small web service. The settings come from the environment."""
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

NAME, CODE = os.environ["NAME"], os.environ["CODE"]


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        try:
            with open(os.environ["DATA"], encoding="utf-8") as f:
                status, reply = 200, {"service": NAME, "code": CODE, "data": f.read().strip()}
        except OSError as error:
            status, reply = 503, {"service": NAME, "error": str(error)}
        body = (json.dumps(reply) + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


address = (os.environ["ADDRESS"], int(os.environ["PORT"]))
print(f"{NAME} listening on {address[0]}:{address[1]}", flush=True)
HTTPServer(address, Handler).serve_forever()
