"""Tiny forward proxy for tests: CONNECT tunnels and absolute-form HTTP forwarding.
Usage: proxy.py <port> [--auth user:password]
GET /__proxy-log on the proxy itself returns what it has seen (JSON list)."""
import argparse, base64, json, select, socket, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = []

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass

    def _authorised(self):
        if not AUTH:
            return True
        want = "Basic " + base64.b64encode(AUTH.encode()).decode()
        if self.headers.get("Proxy-Authorization") == want:
            return True
        self.send_response(407)
        self.send_header("Proxy-Authenticate", 'Basic realm="gallop"')
        self.send_header("Content-Length", "0")
        self.send_header("Connection", "close")
        self.end_headers()
        self.close_connection = True
        return False

    def do_CONNECT(self):
        LOG.append({"method": "CONNECT", "target": self.path, "auth": self.headers.get("Proxy-Authorization")})
        if not self._authorised():
            return
        host, _, port = self.path.rpartition(":")
        try:
            up = socket.create_connection((host, int(port)), 10)
        except OSError:
            self.send_response(502); self.send_header("Content-Length", "0"); self.end_headers(); return
        self.send_response(200, "Connection established")
        self.end_headers()
        self.wfile.flush()
        c = self.connection
        socks = [c, up]
        try:
            while True:
                r, _, _ = select.select(socks, [], [], 30)
                if not r:
                    break
                for s in r:
                    data = s.recv(65536)
                    if not data:
                        return
                    (up if s is c else c).sendall(data)
        finally:
            up.close()
            self.close_connection = True

    def _forward(self):
        if self.path == "/__proxy-log":
            body = json.dumps(LOG).encode()
            self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body); return
        LOG.append({"method": self.command, "target": self.path, "auth": self.headers.get("Proxy-Authorization")})
        if not self._authorised():
            return
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        rest = self.path.split("://", 1)[1]
        hostport, _, tail = rest.partition("/")
        host, _, port = hostport.partition(":")
        up = socket.create_connection((host, int(port or 80)), 10)
        head = "%s /%s HTTP/1.1\r\n" % (self.command, tail)
        for k, v in self.headers.items():
            if k.lower() not in ("proxy-authorization", "proxy-connection", "connection"):
                head += "%s: %s\r\n" % (k, v)
        head += "Via: 1.1 gallop-test-proxy\r\nConnection: close\r\n\r\n"
        up.sendall(head.encode() + body)
        data = b""
        while True:
            chunk = up.recv(65536)
            if not chunk:
                break
            data += chunk
        up.close()
        self.wfile.write(data)
        self.close_connection = True

    do_GET = do_POST = do_PUT = do_DELETE = do_HEAD = do_PATCH = do_OPTIONS = _forward

class Server(ThreadingHTTPServer):
    daemon_threads = True
    def handle_error(self, request, client_address):
        pass

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("port", type=int)
    ap.add_argument("--auth")
    a = ap.parse_args()
    AUTH = a.auth
    Server(("127.0.0.1", a.port), Handler).serve_forever()
