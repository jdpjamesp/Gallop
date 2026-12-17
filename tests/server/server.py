"""Local HTTP test server for Gallop integration tests (stdlib only).

Usage: python tests/server/server.py [port]   (default 8765, binds 127.0.0.1 only)
"""
import json
import sys
import time
from urllib.parse import parse_qs, urlsplit
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):  # keep test output quiet
        pass

    def _wants_close(self):
        return "close" in (self.headers.get("Connection") or "").lower()

    def _send(self, status, body=b"", ctype="text/plain; charset=utf-8", extra=None,
              length=True, send_body=True, keep=True):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        if length:
            self.send_header("Content-Length", str(len(body)))
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        # persistent unless the client asked to close, the body is close-delimited, or keep=False
        keep = keep and length and not self._wants_close()
        if not keep:
            self.send_header("Connection", "close")
        self.end_headers()
        if send_body and status not in (204, 304):
            self.wfile.write(body)
        self.close_connection = not keep

    def _send_chunked(self, data, send_body=True, size=1000):
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Transfer-Encoding", "chunked")
        self.send_header("Trailer", "X-Checksum")
        keep = not self._wants_close()
        if not keep:
            self.send_header("Connection", "close")
        self.end_headers()
        if send_body:
            for i in range(0, len(data), size):
                part = data[i:i + size]
                self.wfile.write(b"%x;ext=1\r\n" % len(part) + part + b"\r\n")
            self.wfile.write(b"0\r\nX-Checksum: %d\r\n\r\n" % sum(data))
        self.close_connection = not keep

    def _body(self):
        return self._request_body

    def _redirect(self, code, location, extra_cookie=None):
        extra = {"Location": location}
        if extra_cookie:
            extra["Set-Cookie"] = extra_cookie
        self._send(code, b"moved", extra=extra, send_body=self.command != "HEAD")

    def _route(self, send_body=True):
        # always consume the request body, or it would corrupt the next request on a kept-alive connection
        n = int(self.headers.get("Content-Length") or 0)
        self._request_body = self.rfile.read(n) if n else b""
        parts = urlsplit(self.path)
        path = parts.path
        if path.startswith("/r/"):
            # /r/<status>?to=<location>  - respond with that status and Location
            code = int(path.rsplit("/", 1)[1])
            self._redirect(code, parse_qs(parts.query)["to"][0])
        elif path.startswith("/redirect/"):
            hops = int(path.rsplit("/", 1)[1])
            self._redirect(302, "/redirect/%d" % (hops - 1) if hops > 0 else "/hello")
        elif path == "/redirect-loop":
            self._redirect(302, "/redirect-loop")
        elif path.startswith("/cookie/set/"):
            # /cookie/set/<name>=<value>[;attrs]  -> sets the cookie, then redirects to /cookie/echo
            self._redirect(302, "/cookie/echo", extra_cookie=path.split("/cookie/set/", 1)[1] + "; Path=/")
        elif path == "/cookie/echo":
            self._send(200, (self.headers.get("Cookie") or "").encode(), send_body=send_body)
        elif path == "/hello":
            self._send(200, b"hello", send_body=send_body)
        elif path == "/echo":
            body = self._body()
            payload = {
                "method": self.command,
                "path": self.path,
                "headers": {k: v for k, v in self.headers.items()},
                "body": body.decode("utf-8", "replace"),
                "bodyLength": len(body),
            }
            self._send(200, json.dumps(payload).encode(), "application/json",
                       send_body=send_body)
        elif path.startswith("/status/"):
            code = int(path.rsplit("/", 1)[1])
            self._send(code, ("status %d" % code).encode(), send_body=send_body)
        elif path.startswith("/bytes/"):
            n = int(path.rsplit("/", 1)[1])
            unit = bytes(range(256))
            data = (unit * (n // 256 + 1))[:n]
            self._send(200, data, "application/octet-stream", send_body=send_body)
        elif path.startswith("/slow/"):
            # /slow/<ms>: wait before answering at all
            time.sleep(int(path.rsplit("/", 1)[1]) / 1000.0)
            self._send(200, b"slow", send_body=send_body)
        elif path.startswith("/stall/"):
            # /stall/<ms>: send the head and half the body, pause, then the rest
            self.send_response(200)
            self.send_header("Content-Length", "10")
            self.end_headers()
            self.wfile.write(b"12345")
            self.wfile.flush()
            time.sleep(int(path.rsplit("/", 1)[1]) / 1000.0)
            self.wfile.write(b"67890")
            self.close_connection = True
        elif path.startswith("/trickle/"):
            # /trickle/<n>: n one-byte chunks 100 ms apart (never idle long, but slow overall)
            n = int(path.rsplit("/", 1)[1])
            self.send_response(200)
            self.send_header("Content-Length", str(n))
            self.end_headers()
            for _ in range(n):
                self.wfile.write(b"x")
                self.wfile.flush()
                time.sleep(0.1)
            self.close_connection = True
        elif path == "/client-port":
            # identifies the TCP connection: the same port twice means the connection was reused
            self._send(200, str(self.client_address[1]).encode(), send_body=send_body)
        elif path == "/close-after":
            self._send(200, str(self.client_address[1]).encode(), send_body=send_body, keep=False)
        elif path == "/drop-after":
            # promises keep-alive, then drops the connection: the next request on it meets EOF
            self._send(200, str(self.client_address[1]).encode(), send_body=send_body)
            self.close_connection = True
        elif path == "/close-delimited":
            self._send(200, b"until the socket closes", length=False, send_body=send_body)
        elif path.startswith("/chunked/"):
            n = int(path.rsplit("/", 1)[1])
            unit = bytes(range(256))
            data = (unit * (n // 256 + 1))[:n]
            self._send_chunked(data, send_body)
        elif path == "/unicode":
            self._send(200, "héllo wörld".encode("utf-8"), send_body=send_body)
        else:
            self._send(404, b"not found", send_body=send_body)

    def do_GET(self):
        self._route()

    def do_HEAD(self):
        self._route(send_body=False)

    def do_POST(self):
        self._route()

    do_PUT = do_PATCH = do_DELETE = do_OPTIONS = do_POST


class QuietServer(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        pass  # clients aborting on purpose (timeout tests) are not interesting


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    QuietServer(("127.0.0.1", port), Handler).serve_forever()
