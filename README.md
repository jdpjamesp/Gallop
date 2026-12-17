# Gallop

A fast, pure-ABL HTTP client for OpenEdge, built for consuming REST APIs.

**Status:** pre-alpha. Bodies (JSON/form/multipart/file streaming), Basic/Bearer auth and http proxies ([docs](docs/BODIES-AND-AUTH.md)), plain-HTTP/1.1 and https (TLS 1.2/1.3, see [docs/TLS.md](docs/TLS.md)) work: all verbs, text/JSON bodies, `Content-Length`, chunked and read-until-close responses, keep-alive connection pooling, redirects, read/total timeouts, cookies and default headers. gzip/deflate responses are decompressed in pure ABL (see [docs/COMPRESSION.md](docs/COMPRESSION.md)). Still to come: docs, examples and the first release. See [PLAN.md](PLAN.md).

## Goals
- 100% ABL: no .NET, no Java, nothing extra to deploy.
- Fast on large payloads (the main weakness of `OpenEdge.Net.HttpClient`).
- Reliable TLS 1.2 / 1.3 (the versions OpenEdge client sockets support) with SNI, typed certificate errors and easy CA-store handling.
- Feature complete for REST: all verbs, JSON/text/binary/form/multipart bodies, chunked and gzip responses, redirects, auth, proxy, cookies, keep-alive, timeouts.
- Developed test-first with ABLUnit.

## Performance
Download time (median ms; 500 MB is a single run), localhost against `tests/server/server.py`, keep-alive, 16 KB chunks,
OpenEdge 12.8 on Windows. "Stock" is `OpenEdge.Net.HTTP.ClientBuilder`; ".NET" is `System.Net.Http.HttpClient` via the CLR bridge.
Reproduce with `bench/Benchmark.p` (see its header).

| Size | Framing | Gallop | Stock OpenEdge.Net | .NET HttpClient |
|---|---|---:|---:|---:|
| 1 KB | Content-Length | 2 | 63 | 1 |
| 1 KB | chunked | 3 | 78 | 1 |
| 1 MB | Content-Length | 6 | 454 | 10 |
| 1 MB | chunked | 10 | 546 | 5 |
| 50 MB | Content-Length | **63** | 17,078 | 172 |
| 50 MB | chunked | 252 | 18,064 | 279 |
| 500 MB | Content-Length | **690** | 201,244 | 1,635 |
| 500 MB | chunked | 2,338 | 184,800 | 2,281 |

Gallop is 70-300x faster than the stock client from 1 MB up, and level with or faster than .NET on large bodies
(1 MB chunked is the one case .NET still wins clearly). Compressed responses inflate at roughly 10 MB/s of output;
see [docs/COMPRESSION.md](docs/COMPRESSION.md).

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
**OpenEdge 12.8 or later.** That is the only release it is developed and tested on; older releases (including 12.2) are not tested and not supported. Developed on Windows; Linux testing via Docker is planned.

## Use at your own risk
Gallop is provided free of charge and **"as is", without warranty of any kind**. You use it entirely at your own risk. The author does not provide support, bug-fix commitments, security guarantees or updates, and is not liable for any loss or damage arising from its use. Issues and pull requests may be read, but there is no promise of a response. Test it thoroughly in your own environment before relying on it.

## Licence
MIT, see [LICENSE](LICENSE). The licence's warranty and liability disclaimer applies.
