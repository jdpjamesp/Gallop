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
- `Transport/Tls` – protocol selection (`SSL-PROTOCOL`/session `SSL-*` options: TLS 1.2/1.3 only - OpenEdge 12.8 client sockets reject 1.0/1.1), SNI, cert-store/verify-hostname, client certs, clear diagnostics for 9318 errors.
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
3. **TLS**: https, SNI, version negotiation matrix test vs. servers pinned to 1.2/1.3 (1.0/1.1-only servers must give a typed error) (`openssl s_server`), hostname verification, client certs.
4. **Bodies & auth**: JSON, form, multipart, file streaming, Basic/Bearer, proxy.
5. **Compression** (inflate in ABL) and perf tuning against benchmark.
6. **Docs, examples, release** (tag v0.1.0, GitHub Actions can't run OpenEdge → document manual test run).
   - **Done in 0.1.0:** reverse-proxy tests, debug tracing, examples, `Version.cls`, release build. Tagged `v0.1.0`.
   - **Optional debug tracing** (agreed 2026-12-17): `Client:Trace` takes a small writer interface (`ITraceWriter`); default sink is `LOG-MANAGER:WRITE-MESSAGE` (works with `-clientlog`), plus file/stdout sinks. Logs request line + headers, status + headers, timings (connect, first byte, total), bytes in/out, pooled-connection reuse, redirect hops and decode ratios. Safe by default: no bodies, `Authorization`/`Cookie`/`Proxy-Authorization` values redacted; bodies are an explicit opt-in with a size cap. Zero cost when unset. Deliberately **not** built on `OpenEdge.Net.HTTP.Trace` (its `TraceableRequest`/`ExchangeData` are tied to the stock client's types and would add an `OpenEdge.Net.pl` dependency Gallop does not otherwise have). Tests first, plus a leak scenario.

## Critical files (to be created)
`.gitignore`, `README.md`, `openedge-project.json`, `src/Gallop/Http/*.cls`, `tests/**/*.cls` (ABLUnit), `bench/Benchmark.p`, `tests/server/` (local test server scripts).

## Verification
- ABLUnit suite run via `_progres -b` / `prowin` with `ABLUnitCore`, covering parser edge cases (split chunk boundaries, bad headers, partial reads).
- Integration tests against local server for each verb/body/auth/redirect/cookie case.
- TLS matrix: Python `ssl` test server pinned per version, expired/self-signed/hostname-mismatch certs expect typed errors.
- Benchmark: Gallop must beat stock client on ≥1 MB bodies; record numbers in README.
- `git status`/`git ls-files | grep -i mcp` returns nothing before first push.

## Open items to confirm during execution
License choice; repo private vs public; minimum OpenEdge version supported: **decided 2026-12-17: 12.8+** (the only release the author can test; no code for older releases).

## Addendum: TDD, Linux/Docker, releases

### TDD
- Strict red → green → refactor: no production class is written without a failing ABLUnit test first. Every phase above starts with its tests.
- Design for testability: the socket sits behind an `ISocketTransport` interface so the parser, writer, redirect/cookie/auth logic and pool are unit-tested with an in-memory fake transport (no network, split-read and partial-chunk cases are trivial to script).
- Test layers: **unit** (fake transport, fast, run on every change) → **integration** (local test server over plain HTTP) → **TLS matrix** (`openssl s_server` per protocol version) → **benchmarks** (not pass/fail, tracked).
- Layout: `src/Gallop/...` (library only) and `tests/Gallop/...` (mirrors src, `*Test.cls`), `tests/server/` and `bench/` kept outside `src` so they never ship.
- A single entry script `build/test.ps1` (and `build/test.sh` later) runs the ABLUnit suite headless and exits non-zero on failure; coverage tracked via ABLUnit/profiler output where feasible, with a goal of testing every branch of the wire parser.

### Linux via Docker (later, designed in now)
- **Prepared (2026-12-17):** `tests/docker/Dockerfile` + `run.sh` (`OE_LINUX=/path/to/linux/dlc tests/docker/run.sh`), `build/test.sh` is OS-aware. OpenEdge itself is mounted, never baked in. Verified without OpenEdge: openssl 3.5 cert generation and the Python servers run on Linux. **Verified 2026-12-17 on Linux OpenEdge 12.8.12: 391/391 pass.** Linux differences found and fixed: a refused connect with `-clientConnectTimeout` reports success (check `connected()`); bare relative upload paths are searched on the PROPATH, not the cwd; a relative `-T` breaks ABLUnit XREF.
- Keep the code path-agnostic from day one: use `/` in paths, `os-getenv`, no Windows-only calls, no CRLF assumptions in source (`.gitattributes` with `* text=auto`, `*.cls eol=lf`).
- Test server and TLS fixtures run in containers (`docker-compose` under `tests/docker/`); the OpenEdge test runner image is added later. Until then Windows is the reference platform.

### Release build (source-only .pl)
**Superseded in 0.1.0:** a `.pl` cannot serve source to the compiler, so the release `.pl` holds r-code for OpenEdge 12.8.12 and the zip carries the source. See the README's Releases section. The original plan follows.
- We ship **source**, not r-code, so there is no compile step and no per-OpenEdge-version build. One `Gallop-<version>.pl` works everywhere the source is valid.
- `build/build-release.ps1`: runs `prolib` over `src/` only (never `tests/`, `bench/`, `build/`) to produce `Gallop-<version>.pl`, plus a zip of the same source for people who prefer a PROPATH directory. Tests are excluded by construction because only `src/` is passed in.
- Caveat to document in the README: source in a library is compiled on first use by the AVM, which needs a compiler licence on the machine (full development licence, not runtime-only), and costs start-up time per session. Users who only have runtime licences must compile it themselves into r-code. We could later offer a `compile.p` helper script for that.
- `prolib` is the only OpenEdge dependency, and it ships with every install; GitHub-hosted runners don't have it. So the `.pl` is built locally and uploaded with `gh release create vX.Y.Z build/out/*`, wrapped in `build/release.ps1`. A tag-triggered workflow still runs checks on GitHub (version matches tag, no tests/mcp files in `src/`, CHANGELOG entry present).
- Versioning: SemVer, version held in one place (`src/Gallop/Version.cls`), changelog in `CHANGELOG.md`.

## Reverse-proxy compatibility (requirement, from user feedback)
**Status (0.1.0):** implemented and covered by `tests/Gallop/Http/ReverseProxyTest.cls`, `ClientKeepAliveTest` and `ResponseParserTest` (Keep-Alive hint, duplicate Content-Length, folded headers, proxy error pages, idle-socket retry). Not covered: wildcard/SAN certificate matching behind a TLS-terminating proxy (an OpenEdge-level check) and a real-socket proxy fixture.
Someone reported that `OpenEdge.Net.HttpClient` struggles with reverse proxies (nginx, HAProxy, Apache, Traefik, cloud load balancers). Gallop must work behind them. Add a "reverse proxy" test pass (extend `tests/server/server.py` or add a proxy fixture) covering at least:
- HTTP/1.0 and HTTP/1.1 responses from proxies; `Connection: close` / `keep-alive` / `Keep-Alive: timeout=N` handling (drop pooled connections the proxy will close; retry idempotent requests).
- Chunked and `Transfer-Encoding` bodies with trailers; responses with no body (204/304/HEAD); `Content-Length` + chunked precedence.
- 502/503/504 and proxy error pages (HTML bodies), 100-continue and `Expect` handling, `Via`/`X-Forwarded-*` untouched.
- Correct `Host` header (including non-default port), relative and absolute `Location` redirects, redirects rewritten by the proxy, path prefixes (`/app/...`).
- TLS termination at the proxy (SNI to the proxy host, wildcard/SAN certs), https->http redirects.
- Idle timeouts: proxy closing an idle keep-alive socket between requests must not surface as an error.

## Headers are never silently dropped (requirement, from community feedback)
Community feedback: `OpenEdge.Net.HttpClient` ignores most headers by default. Gallop must not. Rules:
- Every header the caller sets on a request is sent verbatim (name case preserved, multiple values kept, order preserved); only CR/LF injection is refused. Gallop adds only what HTTP requires (`Host`, `Content-Length`/`Transfer-Encoding`, `Connection`) and never overrides a caller-set value for these.
- Every response header is kept on `Response:Headers`, including duplicates (e.g. `Set-Cookie`), unusual and `X-*` headers; none are filtered or interpreted away.
- Default headers (`Client:DefaultHeaders`) apply to every request, including redirected ones (credentials dropped cross-origin only).
- Add tests: a request with many custom/standard headers arrives intact at `/echo`; response headers incl. duplicates round-trip.
