# Gallop

A fast, pure-ABL HTTP client for OpenEdge, built for consuming REST APIs.

**Status:** v0.1.0, first release. All verbs; text, JSON, form, multipart and file-streaming bodies; Basic/Bearer auth; http proxies; http/1.1 over plain sockets and https (TLS 1.2/1.3); `Content-Length`, chunked and read-until-close responses; keep-alive pooling (works behind reverse proxies); redirects; timeouts; cookies; default headers; gzip/deflate decoding in pure ABL; opt-in debug tracing. See [PLAN.md](PLAN.md) and [CHANGELOG.md](CHANGELOG.md).

## Quick start
Put `Gallop-<version>.pl` on the PROPATH (or `src/` when working from a checkout), then:

```abl
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

define variable oClient as Client   no-undo.
define variable oResp   as Response no-undo.

oClient = new Client().
oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/latest")
                            :Query("base", "EUR"):Build()).
if oResp:IsSuccess then
    message cast(oResp:AsJson(), JsonObject):GetCharacter("date").
oClient:Close().
```

HTTP error statuses (404, 500, ...) come back as ordinary responses; transport problems raise typed errors
(`ConnectError`, `TimeoutError`, `TlsError` and subclasses, `DecompressionError`, ...). The Client keeps idle connections
open for reuse, so create one and share it; call `Close()` when done.

Runnable examples are in [examples/](examples/): GET and POST JSON, downloading to a file, auth/cookies/default headers,
error handling and timeouts, compression and tracing. Run one with `build/example.sh examples/01-get-json.p`.

## Documentation
| Topic | Doc |
|-------|-----|
| Bodies, auth, proxies | [docs/BODIES-AND-AUTH.md](docs/BODIES-AND-AUTH.md) |
| TLS, certificates, CA stores | [docs/TLS.md](docs/TLS.md) |
| gzip/deflate, limits | [docs/COMPRESSION.md](docs/COMPRESSION.md) |
| Debug tracing | [docs/TRACING.md](docs/TRACING.md) |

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

On Linux (OpenEdge 12.8.12 for Linux in Docker on the same machine; .NET 6 `HttpClient` via the CLR bridge, started with `-clrnetcore`; median ms; Gallop and .NET from one run, stock from an earlier one):

| Size | Framing | Gallop | Stock OpenEdge.Net | .NET HttpClient |
|---|---|---:|---:|---:|
| 1 KB | Content-Length | 44 | 114 | 44 |
| 1 KB | chunked | 44 | 109 | 43 |
| 1 MB | Content-Length | 2 | 479 | 2 |
| 1 MB | chunked | 3 | 666 | 4 |
| 50 MB | Content-Length | **53** | 19,762 | 78 |
| 50 MB | chunked | 166 | 28,164 | **86** |
| 500 MB | Content-Length | **478** | not run | 1,013 |
| 500 MB | chunked | 1,600 | not run | **832** |

The 44 ms at 1 KB is a Nagle/delayed-ACK stall caused by the Python test server sending headers and body separately
(every client sees it), not a client cost. On Linux Gallop beats .NET on Content-Length bodies (about 2x at 500 MB) but
.NET is about 2x faster on large chunked bodies.

Gallop is 70-400x faster than the stock client from 1 MB up, and level with or faster than .NET on Content-Length
bodies; .NET is faster on large chunked bodies on Linux. Compressed responses inflate at roughly 10 MB/s of output;
see [docs/COMPRESSION.md](docs/COMPRESSION.md).

## Layout
| Path | Purpose |
|------|---------|
| `src/Gallop/` | The library |
| `examples/` | Runnable examples |
| `docs/` | Topic documentation |
| `tests/Gallop/` | ABLUnit tests, mirroring `src/` |
| `tests/server/`, `tests/docker/` | Local test servers and Docker fixtures |
| `bench/` | Benchmarks against the stock client |
| `build/` | Test and release scripts |

## Releases
A release is `Gallop-<version>.pl` (r-code for OpenEdge 12.8, no licence needed to run) plus a zip containing the library, the source, docs and examples. Build both with `powershell build/build-release.ps1` (output in `dist/`); the version comes from `src/Gallop/Version.cls`. Using another OpenEdge release means compiling `src/` yourself, which is unsupported (see below).

## Requirements
**OpenEdge 12.8 or later.** That is the only release it is developed and tested on; older releases (including 12.2) are not tested and not supported. Developed on Windows; Linux testing via Docker is planned.

## Use at your own risk
Gallop is provided free of charge and **"as is", without warranty of any kind**. You use it entirely at your own risk. The author does not provide support, bug-fix commitments, security guarantees or updates, and is not liable for any loss or damage arising from its use. Issues and pull requests may be read, but there is no promise of a response. Test it thoroughly in your own environment before relying on it.

## Licence
MIT, see [LICENSE](LICENSE). The licence's warranty and liability disclaimer applies.
