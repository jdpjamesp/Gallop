# Gallop API reference

Every public class you are likely to use, with its defaults. New to Gallop? Start with [Getting started](GETTING-STARTED.md).

| Group | Classes |
|---|---|
| Core | [Client](#client) · [RequestBuilder](#requestbuilder) · [Request](#request) · [Response](#response) · [HeaderCollection](#headercollection) · [Url](#url) |
| Request bodies | [FormData](#formdata) · [MultipartBody](#multipartbody) · [FileBody](#filebody) · [IBodySource](#ibodysource) · [UrlEncoder](#urlencoder) |
| Options and helpers | [CookieJar](#cookiejar) · [ProxyOptions](#proxyoptions) · [TlsOptions](#tlsoptions) · [ConnectionPool](#connectionpool) · [ByteBuffer](#bytebuffer) · [Trace writers](#trace-writers) · [ContentDecoder](#contentdecoder) |
| Errors and the rest | [Error classes](#error-classes) · [Version](#version) · [Custom transports](#custom-transports) |

Signatures are written `Name(parameter as type) : return type`. Classes inherit `Progress.Lang.Object` unless stated.

---

## Client

`Gallop.Http.Client`

Sends requests. It keeps idle connections for reuse, so create one, share it and call `Close()` when done.

| Constructor | |
|---|---|
| `new Client()` | Uses real sockets. |
| `new Client(poFactory as ITransportFactory)` | Uses a [custom transport](#custom-transports), such as a fake in unit tests. |

| Method | |
|---|---|
| `Execute(poRequest as Request) : Response` | Sends the request, follows redirects and returns the final response. |
| `Close() : void` | Closes idle connections. The client stays usable. |

### Connections and timeouts

| Property | Type | Default | Purpose |
|---|---|---|---|
| `ConnectTimeout` | integer | 10000 | Milliseconds to connect, including the TLS handshake. 0 uses the OpenEdge default (about 40 s). |
| `ReadTimeout` | integer | 30 | Seconds to wait for data on each read. 0 is unlimited; 1 to 3 behave as about 2. |
| `TotalTimeout` | integer | 0 | Seconds for one `Execute`, including redirects. 0 is none. |
| `KeepAlive` | logical | true | Reuse connections. |
| `Pool` | [ConnectionPool](#connectionpool) | (read only) | Idle connection settings. |
| `Proxy` | [ProxyOptions](#proxyoptions) | unknown | Forward proxy for `http://` requests. |
| `Tls` | [TlsOptions](#tlsoptions) | `new TlsOptions()` | TLS settings for `https://` requests. |

### Requests and redirects

| Property | Type | Default | Purpose |
|---|---|---|---|
| `DefaultHeaders` | [HeaderCollection](#headercollection) | empty (read only) | Added to requests that do not set them. Use one value per name: only the first is sent. |
| `Cookies` | [CookieJar](#cookiejar) | unknown | Assign a jar to store and send cookies. |
| `FollowRedirects` | logical | true | Follow 301, 302, 303, 307 and 308 responses that carry a `Location` header. |
| `MaxRedirects` | integer | 10 | Redirects followed before `TooManyRedirectsError`. |

### Size limits and compression

| Property | Type | Default | Purpose |
|---|---|---|---|
| `MaxHeaderSize` | int64 | 65536 | Largest response header block, in bytes. |
| `MaxResponseSize` | int64 | 0 | Largest body on the wire, in bytes. 0 is unlimited. |
| `ReadBufferSize` | integer | 65536 | Bytes per socket read, and per chunk of a streamed upload. |
| `Decompress` | logical | true | Ask for and decode gzip and deflate. |
| `MaxDecodedSize` | int64 | 536870912 | Largest decoded body, in bytes. |
| `VerifyChecksum` | logical | true | Check the gzip CRC-32 or zlib Adler-32. |
| `ChecksumLimit` | int64 | 262144 | Checksums are checked up to this compressed size, in bytes. |

### Tracing

| Property | Type | Default | Purpose |
|---|---|---|---|
| `Trace` | [ITraceWriter](#trace-writers) | unknown | Where the debug trace goes. Unknown means no tracing. |
| `TraceBodies` | logical | false | Include text bodies in the trace. |
| `TraceBodyLimit` | integer | 1024 | Bytes of each body traced, up to 30000. |
| `RedactedHeaders` | character | see below | Values masked in traces, and headers dropped on a redirect to another origin. |
| `RedactedQueryParams` | character | see below | Query parameters whose values are masked in traces. |

Default `RedactedHeaders`: `Authorization,Proxy-Authorization,Cookie,Set-Cookie,X-Api-Key,Api-Key,DB-Api-Key,X-Auth-Token`

Default `RedactedQueryParams`:
`key,api_key,apikey,token,access_token,auth,password,passwd,secret,client_secret,sig,signature`

### Redirects

| Status | Method and body of the next request |
|---|---|
| 301, 302 | POST becomes GET without a body. Other methods keep their method and body. |
| 303 | Becomes GET without a body. HEAD stays HEAD. |
| 307, 308 | Method and body are kept. |

A change of origin (scheme, host or port) drops `Authorization`, `Proxy-Authorization`, `Cookie`, `Host` and every header in
`RedactedHeaders`. If a jar is assigned, its cookies for the new host are still sent.

### Retries

If a reused connection turns out to be dead before any response arrives, GET, HEAD, PUT, DELETE, OPTIONS and TRACE requests are
sent once more on a new connection. Timeouts are not retried, and neither are POST and PATCH.

---

## RequestBuilder

`Gallop.Http.RequestBuilder`

Builds a `Request`. Start with a static verb method; every other method returns the builder, except `Build`.

| Static method | |
|---|---|
| `Get`, `Post`, `Put`, `Patch`, `Delete`, `Head`, `Options` `(pcUrl as character) : RequestBuilder` | Starts a request with that method. Raises `InvalidUrlError` for a bad URL. |

| Method | |
|---|---|
| `Header(pcName as character, pcValue as character)` | Sets a header, replacing any of the same name. |
| `Query(pcName as character, pcValue as character)` | Appends a percent-encoded query parameter. |
| `Basic(pcUser as character, pcPassword as character)` | Sets Basic authentication (UTF-8). |
| `Bearer(pcToken as character)` | Sets a Bearer token. |
| `Body(plcText as longchar, pcContentType as character)` | Text body, sent as UTF-8. |
| `Body(poBytes as ByteBuffer, pcContentType as character)` | Binary body. |
| `Json(poJson as JsonConstruct)` | JSON body. |
| `Form(poForm as FormData)` | URL-encoded form body. |
| `Multipart(poBody as MultipartBody)` | Streamed multipart body. |
| `File(pcPath as character, pcContentType as character)` | Streams a file as the whole body. |
| `Source(poSource as IBodySource)` | Streams a custom body. |
| `Build() : Request` | Returns the request. |

If you call more than one body method, the last one wins. `Json`, `Form`, `Multipart`, `File` and `Source` keep a `Content-Type`
that is already set; `Body` replaces it unless you pass a blank or unknown type.

---

## Request

`Gallop.Http.Request`

One request. Usually built with `RequestBuilder`; use the constructor for a method the builder does not offer.

| Constructor | |
|---|---|
| `new Request(pcMethod as character, poUrl as Url)` | The method is upper-cased. |

| Property | Type | Purpose |
|---|---|---|
| `Method` | character (read only) | HTTP method. |
| `Url` | [Url](#url) | Target. |
| `Headers` | [HeaderCollection](#headercollection) (read only) | Request headers. Use `Headers:Add` to send the same name twice. |
| `Body` | [ByteBuffer](#bytebuffer) | In-memory body, or unknown. |
| `BodySource` | [IBodySource](#ibodysource) | Streamed body. Do not set both. |
| `AbsoluteForm` | logical | Set by `Client` when using a proxy. Leave it alone. |

Gallop adds `Host`, `Content-Length` and `Connection` as needed, and defaults for `User-Agent`, `Accept` and `Accept-Encoding`.

---

## Response

`Gallop.Http.Response`

| Property | Type | Purpose |
|---|---|---|
| `StatusCode` | integer | Status code. |
| `ReasonPhrase` | character | Status text. |
| `IsSuccess` | logical | True for 200 to 299. |
| `Headers` | [HeaderCollection](#headercollection) | Response headers. If the body was decoded, `Content-Encoding` and `Content-Length` are removed. |
| `RawHeaders` | [HeaderCollection](#headercollection) | As `Headers`, but always with `Content-Encoding` and `Content-Length` as received. |
| `Trailers` | [HeaderCollection](#headercollection) | Trailer fields of a chunked response. |
| `Body` | [ByteBuffer](#bytebuffer) | Body bytes. |
| `WasDecoded` | logical | True if Gallop decompressed the body. |
| `Url` | [Url](#url) | The final URL, after redirects. |

| Method | |
|---|---|
| `AsLongchar() : longchar` | Body as text, using the `Content-Type` charset, or UTF-8 if there is none. |
| `AsText() : character` | The same as a `character`. Raises an error if the text is too long for one (about 32 KB). |
| `AsJson() : JsonConstruct` | Parsed JSON; `cast` it to `JsonObject` or `JsonArray`. Raises `JsonError` for an empty or invalid body. |
| `SaveToFile(pcFile as character) : void` | Writes the body bytes to a file. |

---

## HeaderCollection

`Gallop.Http.HeaderCollection`

Ordered headers, matched by name without regard to case. Duplicates are allowed. Create an empty one with
`new HeaderCollection()`.

| Member | |
|---|---|
| `Count` (integer, read only) | Number of headers. |
| `Add(pcName as character, pcValue as character) : void` | Appends, keeping any others of the same name. |
| `Set(pcName as character, pcValue as character) : void` | Replaces all headers of that name. |
| `Has(pcName as character) : logical` | Is it present? |
| `Get(pcName as character) : character` | All values joined with `", "`, or unknown if absent. |
| `Remove(pcName as character) : void` | Removes all of that name. |
| `NameAt(piIndex as integer) : character` | Name at a 1-based position, unknown if out of range. |
| `ValueAt(piIndex as integer) : character` | Value at a 1-based position, unknown if out of range. |

---

## Url

`Gallop.Http.Url`

An absolute http or https URL that cannot be changed once created.

| Property (read only) | Type | Purpose |
|---|---|---|
| `Scheme` | character | `http` or `https`. |
| `Host` | character | Lower-cased host. |
| `Port` | integer | Port; 80 or 443 if the URL has none. |
| `PathAndQuery` | character | Path and query. |
| `IsSecure` | logical | True for https. |
| `HostHeader` | character | Host, with the port if it is not the default. |

| Method | |
|---|---|
| `Parse(pcUrl as character) : Url` (static) | Parses an absolute URL. The fragment and any `user:password@` are dropped. Raises `InvalidUrlError`. |
| `Resolve(pcRef as character) : Url` | Resolves a relative reference against this URL. |
| `WithQueryPair(pcEncodedPair as character) : Url` | A copy with an already encoded `name=value` added. |
| `IsSameOrigin(poOther as Url) : logical` | Same scheme, host and port? |

There is no `ToString` override. To print a URL:

```abl
message oResp:Url:Scheme + "://" + oResp:Url:HostHeader + oResp:Url:PathAndQuery.
```

---

## FormData

`Gallop.Http.Body.FormData`

URL-encoded form fields, in the order added. Create one with `new FormData()`. Spaces are encoded as `%20`.

| Method | |
|---|---|
| `Add(pcName as character, pcValue as character) : FormData` | Adds a field and returns itself. |
| `Encoded() : character` | The encoded form text. |

---

## MultipartBody

`Gallop.Http.Body.MultipartBody`, implements [IBodySource](#ibodysource)

A `multipart/form-data` body. Create one with `new MultipartBody()`, which generates a boundary.

| Member | |
|---|---|
| `Boundary` (character, read only) | Boundary string. |
| `ContentType` (character, read only) | Content type, including the boundary. |
| `ContentLength` (int64, read only) | Exact size. Reading it seals the body: later `AddField` or `AddFile` calls raise `InvalidRequestError`. |
| `AddField(pcName as character, pcValue as character) : MultipartBody` | Adds a text field. |
| `AddFile(pcName as character, pcPath as character) : MultipartBody` | Adds a file as `application/octet-stream`. |
| `AddFile(pcName as character, pcPath as character, pcContentType as character) : MultipartBody` | Adds a file with a content type. |

Field and file names must not contain double quotes or line breaks.

---

## FileBody

`Gallop.Http.Body.FileBody`, implements [IBodySource](#ibodysource)

Streams one file. A relative path is looked up in the working directory first, then on the PROPATH. `RequestBuilder:File`
creates one for you.

| Member | |
|---|---|
| `new FileBody(pcPath as character)` | Raises `InvalidRequestError` if the file is missing. |
| `new FileBody(pcPath as character, pcContentType as character)` | The same, with a content type. |
| `ContentLength` (int64, read only) | File size. |
| `ContentType` (character) | Default `application/octet-stream`. |

---

## IBodySource

`Gallop.Http.Body.IBodySource` (interface)

Implement it to stream your own body, and pass it to `RequestBuilder:Source`.

| Member | |
|---|---|
| `ContentLength` (int64, `get`) | Total bytes the body will produce. It must be exact. |
| `ContentType` (character, `get`) | Content type, or blank for none. |
| `Reset() : void` | Start again from the first byte. Called before every send, including redirects and retries. |
| `ReadChunk(poOut as ByteBuffer, piMax as int64) : int64` | Append up to `piMax` bytes to `poOut` and return the count; 0 when finished. |

---

## UrlEncoder

`Gallop.Http.Body.UrlEncoder`

| Static method | |
|---|---|
| `Encode(pcText as character) : character` | Percent-encodes the UTF-8 text, except letters, digits and `-` `.` `_` `~`. |

---

## CookieJar

`Gallop.Http.Cookies.CookieJar`

An in-memory cookie store covering the core of RFC 6265. It has no public suffix list. Create one with `new CookieJar()` and
assign it to `Client:Cookies`.

| Member | |
|---|---|
| `Count` (integer, read only) | Cookies held. |
| `MaxCookies` (integer) | Default 3000; the oldest are dropped beyond that. |
| `FixedNow` (datetime-tz) | Pins the clock, for tests. |
| `Clear() : void` | Empties the jar. |
| `Store(poUrl as Url, poHeaders as HeaderCollection) : void` | Takes `Set-Cookie` headers. `Client` does this for you. |
| `HeaderFor(poUrl as Url) : character` | The `Cookie` header value for a URL, or unknown. |

---

## ProxyOptions

`Gallop.Http.ProxyOptions`

A forward proxy for `http://` requests. See [Bodies, authentication and proxies](BODIES-AND-AUTH.md#proxies) for the https
limitation.

| Member | |
|---|---|
| `new ProxyOptions(pcHost as character, piPort as integer)` | Host and port. |
| `Parse(pcUrl as character) : ProxyOptions` (static) | Parses `http://[user:password@]host[:port]`. The port defaults to 8080. |
| `Host` (character), `Port` (integer), read only | Proxy address. |
| `UserName`, `Password` (character) | Optional Basic credentials. |
| `NoProxy` (character) | Comma list of hosts to reach directly: exact names, `.suffix` domains (which also match the bare domain), or `*`. |
| `AppliesTo(pcHost as character) : logical` | False if the host is in `NoProxy`. |
| `AuthorizationHeader() : character` | The `Proxy-Authorization` value, or unknown. |

---

## TlsOptions

`Gallop.Http.Tls.TlsOptions`

TLS settings, reached through `Client:Tls`. Values must not contain spaces. More in [TLS with Gallop](TLS.md).

| Property | Type | Default | Purpose |
|---|---|---|---|
| `Protocols` | character | blank (both) | `TLSv1.2`, `TLSv1.3` or both, comma separated. |
| `VerifyHost` | logical | true | `false` skips the host name check (insecure). |
| `ServerName` | character | blank | SNI override. Blank uses the URL host. |
| `ReuseSession` | logical | true | TLS session resumption. It is process wide, so set it to `false` if a client certificate must not be inherited. |
| `Ciphers` | character | blank | Passed to OpenEdge unchanged. |
| `SupportedGroups` | character | blank | Passed to OpenEdge unchanged. |
| `ClientCertificate` | character | blank | PEM file for mutual TLS, with an encrypted private key. |
| `ClientCertificatePassword` | character | blank | Password of that key. |

| Method | |
|---|---|
| `ConnectOptions(pcHost as character) : character` | The options string given to the socket. |
| `Fingerprint() : character` | Identifies the settings for pooling. |

Both strings contain the key password if you set one, so do not log them.

---

## ConnectionPool

`Gallop.Http.Transport.ConnectionPool`

Idle keep-alive connections, reached through `Client:Pool`.

| Member | |
|---|---|
| `MaxIdlePerHost` (integer) | Default 4. |
| `IdleTimeoutMs` (int64) | Default 30000. A shorter `Keep-Alive: timeout` from the server takes precedence. |
| `IdleCount` (integer, read only) | Idle connections held. |
| `CloseAll() : void` | Closes all idle connections. |
| `CloseIdle(pcHost as character, piPort as integer, plSecure as logical) : void` | Closes idle connections to one host. |

---

## ByteBuffer

`Gallop.Http.ByteBuffer`

A growable byte buffer over a `memptr`, used for bodies. It frees its memory when it is garbage collected or deleted. Offsets
are 1-based.

| Member | |
|---|---|
| `new ByteBuffer()` | Starts at 8 KB. |
| `new ByteBuffer(piInitialCapacity as int64)` | Pre-sized. |
| `Size` (int64, read only) | Bytes held. |
| `AllocatedBytes` (int64, static, read only) | Total allocated by live buffers, for leak checks. |
| `Append(pmSource as memptr, piOffset as int64, piLength as int64) : void` | Appends bytes. |
| `AppendBuffer(poOther as ByteBuffer) : void` | Appends another buffer. |
| `AppendSlice(poOther as ByteBuffer, piFrom as int64, piLength as int64) : void` | Appends part of another buffer. |
| `AppendLongchar(plcData as longchar, pcCodepage as character) : void` | Appends text encoded in a codepage. |
| `AsLongchar(pcCodepage as character) : longchar` | Decodes to text. |
| `AsCharacter() : character` | Decodes short UTF-8 content. |
| `SaveTo(pcFile as character) : void` | Writes to a file. |
| `CopyTo(pmTarget as memptr, piAt as int64) : void` | Copies everything out; the target must be large enough. |
| `Reserve(piExtra as int64) : void` | Makes room for more bytes. |
| `Clear() : void` | Empties the buffer but keeps the allocation. |

---

## Trace writers

`Gallop.Http.Trace`

Assign one to `Client:Trace`. See [Debug tracing](TRACING.md).

| Type | Use |
|---|---|
| `new FileTraceWriter(pcFile as character)` | Appends timestamped lines to a file. |
| `new LogManagerTraceWriter()` | Writes to the OpenEdge log. |
| `ITraceWriter` (interface) | Implement `Write(pcLine as character) : void` for your own destination. |

---

## ContentDecoder

`Gallop.Http.Compression.ContentDecoder`

Decodes a body yourself, for when you set your own `Accept-Encoding`. Create one with `new ContentDecoder()`.

| Member | |
|---|---|
| `MaxOutput` (int64), `VerifyChecksum` (logical), `ChecksumLimit` (int64) | As `MaxDecodedSize`, `VerifyChecksum` and `ChecksumLimit` on [Client](#client), with the same defaults. |
| `CanDecode(pcEncoding as character) : logical` | Are all the codings supported? |
| `Decode(poBody as ByteBuffer, pcEncoding as character) : ByteBuffer` | Returns a new buffer. |

---

## Error classes

All are in `Gallop.Http.Errors`. Those without a listed parent inherit `Progress.Lang.AppError`.

| Class | Parent | Raised when |
|---|---|---|
| `ConnectError` | | Refused, unreachable, DNS failure or connect timeout, or https through a proxy. |
| `TlsError` | `ConnectError` | TLS failure. Has `Host`, `Port` and `OpenEdgeMessage`. |
| `UntrustedCertificateError` | `TlsError` | Unknown or self-signed issuer. Also has `IssuerFile` and `StorePath`. |
| `ExpiredCertificateError` | `TlsError` | Certificate expired or not yet valid. |
| `HostnameMismatchError` | `TlsError` | Certificate does not match the host. |
| `TlsProtocolError` | `TlsError` | No common protocol, not a TLS port, or handshake rejected. |
| `TlsConfigurationError` | `TlsError` | Bad TLS option. |
| `TimeoutError` | | Read or total timeout. |
| `ProtocolError` | | Invalid HTTP from the server, or a connection closed part way through a response. |
| `ResponseTooLargeError` | `ProtocolError` | `MaxHeaderSize` or `MaxResponseSize` exceeded. |
| `DecompressionError` | `ProtocolError` | Corrupt compressed data. |
| `DecodedSizeLimitError` | `DecompressionError` | `MaxDecodedSize` exceeded. |
| `TooManyRedirectsError` | | `MaxRedirects` exceeded. |
| `InvalidUrlError` | | Bad URL, unsupported scheme or bad proxy URL. |
| `InvalidRequestError` | | Illegal method or header, missing upload file, or multipart misuse. |

---

## Version

`Gallop.Version:Current` is the library version as a character, for example `0.1.3`.

---

## Custom transports

To test without a network, or to supply your own transport, implement these interfaces from `Gallop.Http.Transport` and pass the
factory to the `Client` constructor:

- `ITransportFactory`: `Create()`
- `ISocketTransport`: `Configure`, `Connect`, `Write`, `SetReadTimeout`, `Read`, `Close`

The contract of each method is in the comments of [ISocketTransport.cls](../src/Gallop/Http/Transport/ISocketTransport.cls).

`RequestWriter`, `ResponseParser`, `Inflater`, `Crc32`, `SocketTransport` and `TlsErrorFactory` are public only because ABL needs
them to be. They are internal and may change without notice.
