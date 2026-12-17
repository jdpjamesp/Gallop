# Gallop

A fast, pure-ABL HTTP client for OpenEdge, built for consuming REST APIs.

**Status:** planning / pre-alpha. Nothing usable yet. See [PLAN.md](PLAN.md).

## Goals
- 100% ABL: no .NET, no Java, nothing extra to deploy.
- Fast on large payloads (the main weakness of `OpenEdge.Net.HttpClient`).
- Reliable TLS 1.0 - 1.3 negotiation with clear error diagnostics.
- Feature complete for REST: all verbs, JSON/text/binary/form/multipart bodies, chunked and gzip responses, redirects, auth, proxy, cookies, keep-alive, timeouts.
- Developed test-first with ABLUnit.

## Layout
| Path | Purpose |
|------|---------|
| `src/Gallop/` | The library (the only thing shipped in a release) |
| `tests/Gallop/` | ABLUnit tests, mirroring `src/` |
| `tests/server/`, `tests/docker/` | Local test servers and Docker fixtures |
| `bench/` | Benchmarks against the stock client |
| `build/` | Test and release scripts |

## Releases
Releases ship **source** in a single `Gallop-<version>.pl` (plus a zip). Because the AVM compiles source on first use, the machine needs a compiler licence; runtime-only installs should compile `src/` to r-code themselves.

## Requirements
OpenEdge 12.x. Developed on Windows; Linux testing via Docker is planned.

## Licence
MIT, see [LICENSE](LICENSE).
