import json
from http.server import BaseHTTPRequestHandler, HTTPServer


def response_for(path):
    if path == "/health":
        return 200, {"status": "ok"}
    if path == "/orders":
        return 200, {"orders": [{"id": 1, "item": "book"}]}
    return 404, {"error": "not found"}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        status, data = response_for(self.path)
        body = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
