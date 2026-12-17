# Changelog

All notable changes to Gallop are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/); versions follow [SemVer](https://semver.org/).

## [Unreleased]
- Project scaffolding (phase 0).
- Cookies: opt-in `Client.Cookies` (`CookieJar`: host-only/Domain/Path/Secure/Max-Age/Expires, capped) and `Client.DefaultHeaders`.
- Timeouts: `ReadTimeout` (idle wait per read, default 30 s) and `TotalTimeout` (whole `Execute` incl. redirects), both
  raising `TimeoutError`. Limits of ABL sockets: timeouts are whole seconds (1-3 behave as ~2), and connecting
  cannot be bounded - it ends when the OS gives up (about 40 s on Windows).
- Redirects: 301/302/303/307/308, RFC 3986 reference resolution, credentials dropped cross-origin, MaxRedirects.
- Keep-alive: connection pool (bounded, expiring), transparent retry of idempotent requests on dead pooled connections.
- Chunked transfer decoding (extensions, trailers, any split), with leak scenarios.
- Phase 1: request/response model, request writer, incremental response parser (Content-Length and
  read-until-close), synchronous `Client` over a pluggable socket transport, local test server.
