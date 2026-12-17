# Gallop — a pure-ABL HTTP client for OpenEdge

## Context
OpenEdge.Net.HttpClient is slow on large payloads and flaky with TLS. A .NET-based client fixes this but not every shop can deploy it. Goal: a **pure-ABL**, feature-complete REST client (sync, v1) that is fast on big bodies and negotiates TLS 1.0–1.3.

Findings (OpenEdge 12.8.12 at `C:\Progress\OpenEdge`):
- Source for the stock client is readable: `prolib.exe C:\Progress\OpenEdge\src\netlib\OpenEdge.Net.pl -extract <path>.cls` (target dirs must pre-exist). Key files: `OpenEdge/Net/ServerConnection/ClientSocket.cls`, `OpenEdge/Net/HTTP/Lib/ABLSockets/ABLSocketLibrary.cls`, `HTTP/Filter/Payload/ClientSocketResponseWriter`. Use as reference only, do not copy (licensing); extracted copies stay in scratchpad.
- Perf culprits seen: fixed **8 KB** `ReadBufferSize`; per-read `set-size` + new `Memptr` + event dispatch (`OnDataReceived`) per chunk; body accumulated through `ByteBucket` and re-parsed for chunked/gzip; debug logging builds strings per chunk; WAIT-FOR 'U2' event loop per read.
- TLS flakiness: handled via `TlsClientAuthenticationError` parsing of error 9318 and socket `ssl-server-name`; connect options come from `ClientSocketConnectionParameters`.
- Environment: `gh` authenticated as jdpjamesp, git 2.53, ABLUnit shipped (`gui/ablunit.pl`). `.mcp.json` and `.vscode/mcp.json` contain a live token → **must be gitignored before first commit**.

Decisions: name **Gallop** (package root `Gallop.*`, repo `Gallop`); v1 = full-featured sync client.

## Architecture (all `.cls`, `Gallop.Http`)
- `Client` (facade) / `ClientBuilder` – timeouts, TLS opts, proxy, redirects, pooling, default headers.
- `Request` / `RequestBuilder` (fluent: Get/Post/Put/Patch/Delete/Head/Options), `Response` (status, headers, body accessors: `AsLongchar`, `AsJson`, `AsMemptr`, `SaveToFile`).
- `Transport/Connection` – wraps the socket handle; `ConnectionPool` for keep-alive keyed by host:port:tls.
- `Transport/Tls` – protocol selection (`SSL-PROTOCOL`/session `SSL-*` options: try highest first with TLS1.3→1.0 fallback, configurable min version), SNI, cert-store/verify-hostname, client certs, clear diagnostics for 9318 errors.
- `Wire/RequestWriter`, `Wire/ResponseParser` – hand-written incremental parser: status line, headers, Content-Length, chunked, read-until-close; gzip/deflate via a pure-ABL inflate (the one hard part; fallback: send `Accept-Encoding: identity` by default until inflate lands).
- `Body/*` – JSON, text, form-urlencoded, multipart, file/stream bodies (stream uploads from file in blocks).
- `Auth/*` – Basic, Bearer, custom header; `Cookies/CookieJar`; redirect policy; `Proxy` (HTTP CONNECT).
- `Errors/*` – typed errors (Timeout, Connect, Tls, Protocol, HttpStatus).

## Performance design
1. Blocking read loop (`socket:read(…, READ-AVAILABLE/READ-EXACT-NUM)`) instead of event/WAIT-FOR dispatch; 64–256 KB tunable buffer.
2. One preallocated MEMPTR grown geometrically; with Content-Length, allocate exactly once; chunked: parse in-place by offset (no copying/ByteBucket).
3. Use `COPY-LOB`/`PUT-BYTES` bulk ops, never per-byte loops; avoid per-chunk string building/logging unless level enabled.
4. Option to stream response straight to file (`SaveToFile`) so huge payloads never sit in memory.
5. Connection reuse (keep-alive) to skip TLS handshakes.
6. Benchmark harness comparing against `OpenEdge.Net.HTTP.ClientBuilder` at 1 KB / 1 MB / 50 MB / 500 MB, chunked and not.

## Phases
0. **Repo setup**: `git init` in `c:\dev\HTTPClient`; standard Visual Studio-less ABL `.gitignore` (`*.r`, `*.rcode`, `*.pf` local, `*.lg`, `.builder/`, `.vscode/` local settings, `*.log`, `*.tmp`, `propath` artifacts) **plus `mcp.json`, `.mcp.json`, `mcp.json.bak`/`mcp.json.*.bak`, `*.bak`**; verify with `git status` that no token file is staged; README, LICENSE (MIT, confirm), `openedge-project.json`; `gh repo create Gallop --private` (public after review). Confirm with user before pushing.
1. **Core skeleton + plain HTTP**: Request/Response, writer, parser (Content-Length), sync GET/POST against a local test server (Python `http.server`/httpbin container).
2. **Chunked, keep-alive, redirects, timeouts, headers/cookies**.
3. **TLS**: https, SNI, version negotiation matrix test vs. servers pinned to 1.0/1.1/1.2/1.3 (`openssl s_server`), hostname verification, client certs.
4. **Bodies & auth**: JSON, form, multipart, file streaming, Basic/Bearer, proxy.
5. **Compression** (inflate in ABL) and perf tuning against benchmark.
6. **Docs, examples, release** (tag v0.1.0, GitHub Actions can't run OpenEdge → document manual test run).

## Critical files (to be created)
`.gitignore`, `README.md`, `openedge-project.json`, `src/Gallop/Http/*.cls`, `tests/**/*.cls` (ABLUnit), `bench/Benchmark.p`, `tests/server/` (local test server scripts).

## Verification
- ABLUnit suite run via `_progres -b` / `prowin` with `ABLUnitCore`, covering parser edge cases (split chunk boundaries, bad headers, partial reads).
- Integration tests against local server for each verb/body/auth/redirect/cookie case.
- TLS matrix: `openssl s_server -tls1 / -tls1_1 / -tls1_2 / -tls1_3`, expired/self-signed/hostname-mismatch certs expect typed errors.
- Benchmark: Gallop must beat stock client on ≥1 MB bodies; record numbers in README.
- `git status`/`git ls-files | grep -i mcp` returns nothing before first push.

## Open items to confirm during execution
License choice; repo private vs public; minimum OpenEdge version supported (assume 12.2+; note TLS1.3 needs 12.x).
