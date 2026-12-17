# Debug tracing

Set `Client:Trace` to a writer and Gallop logs what it does. Unset (the default) means no tracing and no cost.

    define variable oClient as Gallop.Http.Client no-undo.
    oClient = new Gallop.Http.Client().
    oClient:Trace = new Gallop.Http.Trace.FileTraceWriter("gallop-trace.log").

Ready-made writers (`Gallop.Http.Trace`): `LogManagerTraceWriter` (OpenEdge log via `LOG-MANAGER:WRITE-MESSAGE`, so it
follows `-clientlog`; set `LOG-ENTRY-TYPES`/`LOGGING-LEVEL` as for any 4GL message) and `FileTraceWriter` (appends,
timestamped). Implement `ITraceWriter:Write(pcLine)` for anything else.

## What you see

    [gallop] * new connection to api.example.com:443 (tls)
    [gallop] > GET https://api.example.com/v1/items?x=1
    [gallop] > Accept-Encoding: gzip, deflate
    [gallop] > Authorization: <redacted>
    [gallop] < 200 OK
    [gallop] < Content-Encoding: gzip
    [gallop] * decoded gzip: 5213 -> 21877 bytes
    [gallop] * done GET https://api.example.com/v1/items?x=1 -> 200 in 143 ms (connect 61 ms, first byte 70 ms); sent 163 bytes, received 5213 bytes

`>` request, `<` response, `*` events (connection new/reused, redirects, decoding, summary with timings and byte counts),
`!` failures (also raised as usual). Retried requests on a dead pooled connection show a second connection line.

## Safe by default

- Values of `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, `X-Api-Key`, `Api-Key`, `DB-Api-Key` and
  `X-Auth-Token` are replaced by `<redacted>`. Add your own names with `Client:RedactedHeaders` (comma list).
- Bodies are **not** traced. `Client:TraceBodies = true` adds text/JSON/XML/form bodies, each cut to
  `TraceBodyLimit` bytes (default 1024); other types only log their size. Bodies can contain secrets: use it only while debugging.
- URLs are traced as given: do not put secrets in query strings.

This is Gallop's own trace. It is deliberately not built on `OpenEdge.Net.HTTP.Trace`, which is tied to the stock client's
request/response types and would make `OpenEdge.Net.pl` a dependency.

## Query-string secrets
Values of query parameters named in `Client:RedactedQueryParams` (default: key, api_key, apikey, token, access_token, auth,
password, passwd, secret, client_secret, sig, signature; case-insensitive) are shown as `<redacted>` in `>`, `*` and `done` lines.
