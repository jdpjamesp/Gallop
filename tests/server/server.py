"""Local HTTP test server for Gallop integration tests (stdlib only).

Usage: python tests/server/server.py [port]   (default 8765, binds 127.0.0.1 only)
"""
import argparse
import gzip
import hashlib
import json
import ssl
import sys
import time
import zlib
from urllib.parse import parse_qs, urlsplit
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def text_body(n):
    """Deterministic, compressible text of exactly n bytes."""
    out = bytearray()
    i = 0
    while len(out) < n:
        out += ("line %d: %s\n" % (i, "lorem ipsum dolor sit amet " * (i % 7 + 1))).encode()
        i += 1
    return bytes(out[:n])


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):  # keep test output quiet
        pass

    def setup(self):
        super().setup()
        # TLS handshake happens here, in the per-connection thread, so a bad client cannot stall the server
        if isinstance(self.request, ssl.SSLSocket):
            self.request.settimeout(10)
            self.request.do_handshake()
            self.request.settimeout(None)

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
        elif path == "/digest":
            # length, SHA-256 and content type of whatever body was sent (for upload tests)
            body = self._body()
            info = {"length": len(body), "sha256": hashlib.sha256(body).hexdigest(),
                    "contentType": self.headers.get("Content-Type"), "method": self.command,
                    "contentLength": self.headers.get("Content-Length")}
            self._send(200, json.dumps(info).encode(), "application/json", send_body=send_body)
        elif path == "/dup-headers":
            # repeated and oddly-cased response headers must all reach the caller
            self.send_response(200)
            self.send_header("Content-Length", "2")
            self.send_header("Set-Cookie", "a=1; Path=/")
            self.send_header("Set-Cookie", "b=2; Path=/")
            self.send_header("X-Multi", "one")
            self.send_header("X-Multi", "two")
            self.send_header("x-lower-case", "yes")
            self.send_header("X-Empty", "")
            self.end_headers()
            self.wfile.write(b"ok")
            self.close_connection = False
        elif path == "/tls-info":
            sock = self.request
            if isinstance(sock, ssl.SSLSocket):
                peer = sock.getpeercert()
                subject = dict(x[0] for x in peer["subject"]) if peer else None
                info = {"tls": True, "version": sock.version(), "cipher": sock.cipher()[0],
                        "sni": getattr(sock, "gallop_sni", None), "clientCert": subject}
            else:
                info = {"tls": False}
            self._send(200, json.dumps(info).encode(), "application/json", send_body=send_body)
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
        elif path.startswith("/bench/"):
            # /bench/<n>[?chunk=<size>]: n bytes, Content-Length framed or (with chunk) chunked in <size> pieces
            n = int(path.rsplit("/", 1)[1])
            chunk = int(parse_qs(parts.query).get("chunk", ["0"])[0])
            block = memoryview(bytes(range(256)) * 256)       # 64 KB pattern, sliced without copying
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            if chunk:
                self.send_header("Transfer-Encoding", "chunked")
            else:
                self.send_header("Content-Length", str(n))
            self.end_headers()
            if send_body:
                left = n
                while left > 0:
                    k = min(left, chunk or len(block), len(block))
                    if chunk:
                        self.wfile.write(b"%x\r\n" % k)
                    self.wfile.write(block[:k])
                    if chunk:
                        self.wfile.write(b"\r\n")
                    left -= k
                if chunk:
                    self.wfile.write(b"0\r\n\r\n")
        elif path.startswith(("/gzip/", "/deflate/", "/rawdeflate/", "/gzip-corrupt/", "/gzip-trunc/",
                              "/gzip-badcrc/", "/gzip-multi/", "/negotiate/", "/gzip-twice/", "/br/")):
            # /<coding>/<n>: n bytes of deterministic text, compressed; X-Plain-Length / X-Plain-Md5 describe the original
            coding, n = path.strip("/").split("/")
            plain = text_body(int(n))
            extra = {"X-Plain-Length": str(len(plain)), "X-Plain-Md5": hashlib.md5(plain).hexdigest().upper(),
                     "X-Custom": "kept"}
            if coding == "negotiate":
                accepted = [a.split(";")[0].strip() for a in (self.headers.get("Accept-Encoding") or "").split(",")]
                coding = "gzip" if "gzip" in accepted else "identity"
            if coding == "identity":
                self._send(200, plain, "text/plain", extra=extra, send_body=send_body)
                return
            if coding == "gzip":
                body = gzip.compress(plain, 6)
            elif coding == "gzip-multi":
                half = len(plain) // 2
                body = gzip.compress(plain[:half]) + gzip.compress(plain[half:])
                coding = "gzip"
            elif coding == "gzip-twice":
                body = gzip.compress(gzip.compress(plain))
                extra["Content-Encoding"] = "gzip, gzip"
                coding = "gzip"
            elif coding == "deflate":
                body = zlib.compress(plain, 6)
            elif coding == "rawdeflate":
                co = zlib.compressobj(6, zlib.DEFLATED, -15)
                body = co.compress(plain) + co.flush()
                coding = "deflate"
            elif coding == "gzip-corrupt":
                b = bytearray(gzip.compress(plain, 6))
                b[len(b) // 2] ^= 0xFF
                body = bytes(b)
                coding = "gzip"
            elif coding == "gzip-badcrc":
                b = bytearray(gzip.compress(plain, 6))
                b[-8] ^= 0x01
                body = bytes(b)
                coding = "gzip"
            elif coding == "gzip-trunc":
                body = gzip.compress(plain, 6)
                body = body[:len(body) // 2]
                coding = "gzip"
            else:   # br: a coding the client never asks for and cannot decode
                body = plain
                coding = "br"
            extra.setdefault("Content-Encoding", coding)
            self._send(200, body, "text/plain; charset=utf-8", extra=extra, send_body=send_body)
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
        pass  # clients aborting on purpose (timeout / TLS-failure tests) are not interesting


VERSIONS = {"1.0": ssl.TLSVersion.TLSv1, "1.1": ssl.TLSVersion.TLSv1_1,
            "1.2": ssl.TLSVersion.TLSv1_2, "1.3": ssl.TLSVersion.TLSv1_3}


def make_tls_context(args):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(args.tls)
    ctx.minimum_version = VERSIONS[args.min]
    ctx.maximum_version = VERSIONS[args.max]
    if VERSIONS[args.min] < ssl.TLSVersion.TLSv1_2:
        ctx.set_ciphers("ALL:@SECLEVEL=0")          # legacy protocols need the lowest security level
    if args.ciphers:
        ctx.set_ciphers(args.ciphers)
    if args.client_ca:
        ctx.load_verify_locations(args.client_ca)
        ctx.verify_mode = ssl.CERT_REQUIRED

    def remember_sni(sock, name, _ctx):
        sock.gallop_sni = name
    ctx.sni_callback = remember_sni
    return ctx


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("port", nargs="?", type=int, default=8765)
    ap.add_argument("--tls", help="PEM file holding certificate chain + private key; serves HTTPS")
    ap.add_argument("--min", default="1.2", choices=VERSIONS)
    ap.add_argument("--max", default="1.3", choices=VERSIONS)
    ap.add_argument("--ciphers")
    ap.add_argument("--client-ca", help="require a client certificate signed by this CA")
    args = ap.parse_args()
    server = QuietServer(("127.0.0.1", args.port), Handler)
    if args.tls:
        server.socket = make_tls_context(args).wrap_socket(server.socket, server_side=True,
                                                           do_handshake_on_connect=False)
    server.serve_forever()
