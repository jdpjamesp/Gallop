# Gallop 0.1.0

First release of Gallop, a pure-ABL HTTP client for OpenEdge 12.8+.

**Use at your own risk.** Gallop is provided free, "as is", without warranty, and **with no support**: no bug-fix
commitments, security guarantees or updates. Issues and pull requests may be read, but a response is not promised.
Test it thoroughly in your own environment before relying on it.

## Highlights
- All verbs; text, JSON, form, multipart and streamed file bodies; Basic/Bearer auth; http proxy; cookies; redirects; timeouts.
- https with TLS 1.2/1.3, SNI, typed certificate errors, client certificates.
- gzip/deflate decoding in pure ABL, with CRC/size checks and a decoded-size cap.
- Keep-alive pooling that behaves behind reverse proxies; opt-in debug tracing with secret redaction.
- Large downloads far faster than the stock `OpenEdge.Net` client (see the README table).

## Install
Put `Gallop-0.1.0.pl` on the PROPATH. It holds r-code built for OpenEdge 12.8 only. The zip also contains the source,
docs and examples.
