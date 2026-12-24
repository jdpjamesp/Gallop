# Changelog

All notable changes to Gallop are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/); versions follow [SemVer](https://semver.org/).

## [Unreleased]

## [0.1.3-oe11] - 2026-12-24
- Backport of 0.1.3 to OpenEdge 11.6/11.7: `define variable` for `var`, a temp-table for the generic `List`, and copies kept under
  the 32K `RAW` limit. Source only.

## [0.1.3] - 2026-12-24
- Fixed: with `Client:TraceBodies` on, `Execute` failed with "Invalid character data found in MEMPTR" (12012) when a text response was
  compressed, was not UTF-8, or was cut by `TraceBodyLimit` inside a multibyte character. Response bodies are now traced after
  decoding, and a body that cannot be shown is noted in the trace instead of failing the request.
- The release zip now includes `build/make-cert-store.sh`, which the TLS docs and `UntrustedCertificateError` refer to.
- Docs: new `docs/GETTING-STARTED.md` (how-to examples) and `docs/API-REFERENCE.md`, linked from the README. Corrected the topic docs where
  they had drifted from the code (redirect bodies, `Content-Length`, `ContentDecoder` usage, trace order and query redaction, Linux status).

## [0.1.2] - 2026-12-18
- Source and tooling only; library behaviour is unchanged. Code style: `var` statements replace `define variable`, with objects initialised in the `var` where possible; unused variables removed.
- Every `_progres` call in the scripts, docs and benchmarks now passes `-q` (quick request). Benchmarks re-measured with it: the stock `OpenEdge.Net` client is about 10x faster than previously reported (Gallop is still roughly 15-40x faster from 1 MB up). README tables updated for Windows and Linux.

## [0.1.1] - 2026-12-17
- Fixed: compiling Gallop from source failed with "X is ambiguous with table1.x and table2.x" (72) when the session had a database
  connected whose schema has a field named like a Gallop class (`url`, `version`, ...), because a bare `Class:Member` is resolved to a
  database field first. All static calls are now fully qualified, and `build/check-schema-clash.sh` compiles `src/` against a
  generated schema with such fields. (r-code in the 0.1.0 `.pl` is not affected; only compiling from source was.)

## [0.1.0] - 2026-12-17
- First release. The `.pl` is r-code built with OpenEdge 12.8.12 only; other releases must compile `src/` themselves (see README, `RCODE-BUILT-WITH.txt`). `Gallop.Version`, `build/build-release.ps1` (r-code `.pl` + zip), `examples/`, README quick start.
- Linux support, tested on OpenEdge 12.8.12 for Linux (Docker harness in `tests/docker/`). Fixed: refused connects raised a STOP, and relative upload paths were searched on the PROPATH only.
- Faster chunked and read-until-close downloads: bodies without a size hint are gathered in 4 MB segments and copied once (500 MB chunked: 2,338 -> 1,429 ms on Windows, 1,600 -> 1,232 ms on Linux), chunk sizes are parsed from bytes with a repeated-size-line fast path, and the read timeout socket option is no longer reset on every read.
- Hardening from the code review: `Client:MaxHeaderSize` / `MaxResponseSize` and `ResponseTooLargeError`; huge Content-Length no longer pre-allocated;
  chunked trailers kept in `Response:Trailers` and not merged when they affect framing/cookies/auth/payload; a response with both
  chunked and Content-Length is not reused; absurd `Keep-Alive` numbers ignored; cross-origin redirects also drop API-key style headers
  (`RedactedHeaders`); redirect Locations and request methods with control characters refused; `RequestBuilder` last body call wins;
  proxy URL validation (port, percent escapes, bracketed IPv6); secret query parameters masked in traces (`RedactedQueryParams`);
  local request errors no longer close healthy pooled connections.
- Debug tracing: `Client:Trace` (`ITraceWriter`; `FileTraceWriter`, `LogManagerTraceWriter`), `TraceBodies`, `TraceBodyLimit`, `RedactedHeaders`. See `docs/TRACING.md`.
- Reverse-proxy hardening: `Keep-Alive: timeout=N, max=M` limits pooled-connection lifetime; identical duplicate `Content-Length` accepted, conflicting values rejected; obsolete folded header lines joined; reverse-proxy test pass.
- Compression (phase 5): pure-ABL inflate for gzip/deflate responses (`Client:Decompress`, on by default; sends
  `Accept-Encoding: gzip, deflate`), decoded-view `Response:Headers` with `RawHeaders`/`WasDecoded`, CRC-32/Adler-32/ISIZE
  checks (`ChecksumLimit`), `MaxDecodedSize` bomb guard, `DecompressionError`/`DecodedSizeLimitError`. See `docs/COMPRESSION.md`.
- `ByteBuffer` bulk copies use `copy-lob` (one copy instead of four on growth): 50 MB Content-Length download 227 -> 63 ms, chunked 765 -> 252 ms.
- Live smoke run against real APIs (`build/live.sh`, `tests/live/`): Frankfurter FX, BVG/Transitous transit data, the official DB StaDa API (needs a free key via `GALLOP_DB_CLIENT_ID`/`GALLOP_DB_API_KEY`),
  httpbin (gzip, deflate, redirects, 404), jsonplaceholder POST, plain http. Opt-in, needs internet; not in `build/test.sh`.
- Benchmark harness `bench/Benchmark.p` (Gallop vs stock `OpenEdge.Net` vs .NET `HttpClient`).
- Project scaffolding (phase 0).
- Cookies: opt-in `Client.Cookies` (`CookieJar`: host-only/Domain/Path/Secure/Max-Age/Expires, capped) and `Client.DefaultHeaders`.
- Bodies and auth: `Json`, `Form`, `Multipart` and `File` bodies (the last two stream from disk), `Basic`/`Bearer`,
  `Query`; every request/response header is preserved. HTTP forward proxy for `http://` (`Client:Proxy`, auth, `NoProxy`);
  `https://` cannot be tunnelled through a proxy from OpenEdge sockets. See `docs/BODIES-AND-AUTH.md`.
- TLS (https): TLS 1.2/1.3 via OpenEdge sockets, SNI always sent, `Client:Tls` (`TlsOptions`), `ConnectTimeout`,
  client certificates, typed errors (`UntrustedCertificateError` naming the missing store file, `ExpiredCertificateError`,
  `HostnameMismatchError`, `TlsProtocolError`, `TlsConfigurationError`), `build/make-cert-store.sh` and `docs/TLS.md`.
  TLS 1.0/1.1 are not available on OpenEdge client sockets.
- Timeouts: `ReadTimeout` (idle wait per read, default 30 s) and `TotalTimeout` (whole `Execute` incl. redirects), both
  raising `TimeoutError`. Limits of ABL sockets: timeouts are whole seconds (1-3 behave as ~2), and connecting
  is bounded by `ConnectTimeout` (milliseconds, via `-clientConnectTimeout`).
- Redirects: 301/302/303/307/308, RFC 3986 reference resolution, credentials dropped cross-origin, MaxRedirects.
- Keep-alive: connection pool (bounded, expiring), transparent retry of idempotent requests on dead pooled connections.
- Chunked transfer decoding (extensions, trailers, any split), with leak scenarios.
- Phase 1: request/response model, request writer, incremental response parser (Content-Length and
  read-until-close), synchronous `Client` over a pluggable socket transport, local test server.
