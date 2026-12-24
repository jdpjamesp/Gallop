# Gallop

A fast, pure-ABL HTTP client for OpenEdge, built for consuming REST APIs.

**Status:** v0.1.3. All verbs; text, JSON, form, multipart and file-streaming bodies; Basic/Bearer auth; http proxies; http/1.1 over plain sockets and https (TLS 1.2/1.3); `Content-Length`, chunked and read-until-close responses; keep-alive pooling (works behind reverse proxies); redirects; timeouts; cookies; default headers; gzip/deflate decoding in pure ABL; opt-in debug tracing. See [PLAN.md](PLAN.md) and [CHANGELOG.md](CHANGELOG.md).

**New here? Read [Getting started](docs/GETTING-STARTED.md)**: installation and copy-and-paste examples for every common job, with a full [API reference](docs/API-REFERENCE.md) alongside.

**On OpenEdge 11.6 or 11.7?** There is a separate, untested [backport release](https://github.com/jdpjamesp/Gallop/releases/tag/oe11-v0.1.3), thanks to Sil from Discord.

## Quick start
Put `Gallop-<version>.pl` on the PROPATH (or `src/` when working from a checkout), then:

```abl
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

var Client oClient = new Client().
var Response oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/latest")
                            :Query("base", "EUR"):Build()).
if oResp:IsSuccess then
    message cast(oResp:AsJson(), JsonObject):GetCharacter("date").
oClient:Close().
```

HTTP error statuses (404, 500, ...) come back as ordinary responses; transport problems raise typed errors
(`ConnectError`, `TimeoutError`, `TlsError` and subclasses, `DecompressionError`, ...). The Client keeps idle connections
open for reuse, so create one and share it; call `Close()` when done.

Limits against hostile or broken servers: `Client:MaxHeaderSize` (default 64 KB) and `Client:MaxResponseSize` (default 0 =
unlimited) raise `ResponseTooLargeError`; a huge `Content-Length` is never allocated up front. Chunked trailers are in
`Response:Trailers`; those that could change how a response is handled (framing, cookies, auth, payload headers) are not
merged into `Response:Headers`. Redirects to another origin drop `Authorization`, `Cookie`, and every header in
`Client:RedactedHeaders` (API keys and the like).

Runnable examples are in [examples/](examples/): GET and POST JSON, downloading to a file, auth/cookies/default headers,
error handling and timeouts, compression and tracing. From a checkout on Windows, run one in Git Bash (needs `openssl`) with
`build/example.sh examples/01-get-json.p`.

## Documentation
| Topic | Doc |
|-------|-----|
| **Getting started and how-to examples** | [docs/GETTING-STARTED.md](docs/GETTING-STARTED.md) |
| API reference: every class, property and default | [docs/API-REFERENCE.md](docs/API-REFERENCE.md) |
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
Download time (median ms), localhost against `tests/server/server.py`, keep-alive, 16 KB chunks, OpenEdge 12.8. Each client
was measured in its own process. "Stock" is `OpenEdge.Net.HTTP.ClientBuilder`; ".NET" is `System.Net.Http.HttpClient` via the CLR
bridge. All runs use `_progres -q`. 500 MB is three runs. Reproduce with `bench/Benchmark.p` (run `_progres` with `-q` for every client; see its header; Linux needs `-clrnetcore` and a .NET 6 runtime
for the .NET column).

Windows:

| Size | Framing | Gallop | Stock OpenEdge.Net | .NET HttpClient |
|---|---|---:|---:|---:|
| 1 KB | Content-Length | 1 | 15 | 0 |
| 1 KB | chunked | 1 | 15 | 0 |
| 1 MB | Content-Length | 2 | 47 | 4 |
| 1 MB | chunked | 3 | 63 | 4 |
| 50 MB | Content-Length | **67** | 1,623 | 97 |
| 50 MB | chunked | **103** | 2,293 | 156 |
| 500 MB | Content-Length | 1,046 | 17,339 | 1,050 |
| 500 MB | chunked | **950** | 24,902 | 1,472 |

Linux (OpenEdge 12.8.12 for Linux in Docker on the same machine, `-q` and `-clrnetcore`, .NET 6 runtime):

| Size | Framing | Gallop | Stock OpenEdge.Net | .NET HttpClient |
|---|---|---:|---:|---:|
| 1 KB | Content-Length | 44 | **6** | 44 |
| 1 KB | chunked | 44 | **20** | 44 |
| 1 MB | Content-Length | **2** | 50 | **2** |
| 1 MB | chunked | **2** | 63 | 46 |
| 50 MB | Content-Length | **42** | 1,507 | 65 |
| 50 MB | chunked | 84 | 2,087 | **77** |
| 500 MB | Content-Length | **495** | 15,578 | 898 |
| 500 MB | chunked | **637** | 22,210 | 1,085 |

The 44 ms at 1 KB on Linux is a Nagle/delayed-ACK stall from the Python test server sending headers and body separately (Gallop and
.NET hit it; the stock client happens to avoid it), not a client cost. The machine's load varies between runs, so treat differences under about 20% as noise.

With `-q`, Gallop is roughly 15-40x faster than the stock client from 1 MB up, and level with or faster than .NET on large bodies. Chunked bodies
of unknown size are collected in 4 MB segments and copied once into an exactly sized buffer, which is what keeps them close to
Content-Length speed. Compressed responses inflate at roughly 10 MB/s of output; see [docs/COMPRESSION.md](docs/COMPRESSION.md).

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
A release is `Gallop-<version>.pl` plus a zip containing the library source, docs, examples and `build/make-cert-store.sh`. **The `.pl` holds r-code compiled
with OpenEdge 12.8.12 and works only on that exact release.** On any other release (including other 12.8.x updates) compile `src/`
yourself: compile every `.cls` under `src/` with `src/` on the PROPATH. `RCODE-BUILT-WITH.txt` in the zip states the compiler
release. `build/check-schema-clash.sh` checks that the library still compiles when a database whose fields share Gallop's class names is connected. Build the release with `powershell build/build-release.ps1` (output in `dist/`); the version comes from `src/Gallop/Version.cls`.

## Requirements
**OpenEdge 12.8 or later.** That is the only release it is developed and tested on; older releases (including 12.2) are not tested and not supported. Developed on Windows; the full test suite also passes on Linux (12.8.12, via the Docker harness in `tests/docker/`).

## Use at your own risk
Gallop is provided free of charge and **"as is", without warranty of any kind**. You use it entirely at your own risk. The author does not provide support, bug-fix commitments, security guarantees or updates, and is not liable for any loss or damage arising from its use. Issues and pull requests may be read, but there is no promise of a response. Test it thoroughly in your own environment before relying on it.

## Licence
MIT, see [LICENSE](LICENSE). The licence's warranty and liability disclaimer applies.
