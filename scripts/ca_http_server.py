#!/usr/bin/env python3
"""Serve only the Bridge CA over plain HTTP for LAN download (default :8089).

Normal devices are unaffected unless they fetch this URL and install the CA.
Does not proxy or intercept any other traffic.
"""

from __future__ import annotations

import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

CA_PATH = Path(os.environ.get("CA_PATH", "/config/ca/ca.pem"))
CA_HTTP_PORT = int(os.environ.get("CA_HTTP_PORT", "8089"))
ALLOWED_PATHS = {"/", "/ca.pem", "/tlsbridge-ca.pem"}


class CAHandler(BaseHTTPRequestHandler):
    server_version = "TLSBridgeCA/1.0"

    def do_GET(self) -> None:  # noqa: N802
        path = self.path.split("?", 1)[0]
        if path not in ALLOWED_PATHS:
            self.send_error(404, "Not Found")
            return
        if not CA_PATH.is_file():
            self.send_error(503, "CA not ready")
            return
        data = CA_PATH.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "application/x-pem-file")
        self.send_header(
            "Content-Disposition", 'attachment; filename="tlsbridge-ca.pem"'
        )
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_HEAD(self) -> None:  # noqa: N802
        path = self.path.split("?", 1)[0]
        if path not in ALLOWED_PATHS or not CA_PATH.is_file():
            self.send_error(404 if path not in ALLOWED_PATHS else 503)
            return
        data = CA_PATH.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "application/x-pem-file")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write(f"[ca-http] {self.address_string()} - {fmt % args}\n")


def main() -> int:
    if not CA_PATH.is_file():
        print(f"CA file missing: {CA_PATH}", file=sys.stderr)
        return 1
    httpd = ThreadingHTTPServer(("0.0.0.0", CA_HTTP_PORT), CAHandler)
    print(f"Serving Bridge CA from {CA_PATH} on 0.0.0.0:{CA_HTTP_PORT}", flush=True)
    httpd.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
