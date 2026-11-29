"""Receive the fictional login form behind the Nginx HTTP endpoint."""

from http.server import BaseHTTPRequestHandler, HTTPServer


class LoginHandler(BaseHTTPRequestHandler):
    """Acknowledge form submissions without authenticating or storing them."""

    def do_POST(self):
        """Read the submitted body and acknowledge the demonstration request."""
        try:
            content_length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self.send_error(400)
            return

        if content_length < 1 or content_length > 4096:
            self.send_error(400)
            return

        self.rfile.read(content_length)
        body = b"Fictional login form received over HTTP.\n"
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


HTTPServer(("127.0.0.1", 8080), LoginHandler).serve_forever()