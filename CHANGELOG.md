# Changelog

All notable changes to Gallop are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/); versions follow [SemVer](https://semver.org/).

## [Unreleased]
- Project scaffolding (phase 0).
- Keep-alive: connection pool (bounded, expiring), transparent retry of idempotent requests on dead pooled connections.
- Chunked transfer decoding (extensions, trailers, any split), with leak scenarios.
- Phase 1: request/response model, request writer, incremental response parser (Content-Length and
  read-until-close), synchronous `Client` over a pluggable socket transport, local test server.
