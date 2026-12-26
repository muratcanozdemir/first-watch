"""Says which Pod answered, and on which node."""

import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/client":  # who the Pod thinks is calling
            body = f"{self.client_address[0]}\n".encode()
        else:
            body = f"{os.environ['POD']} on {os.environ['NODE']}\n".encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("", 8080), Handler).serve_forever()
