# Getting started with Gallop

Gallop is a synchronous, pure-ABL HTTP/1.1 client for OpenEdge 12.8 or later. You build a `Request` with `RequestBuilder`,
pass it to `Client:Execute`, and get a `Response` back. This page shows how to do the common jobs; every class, property and
default is in the [API reference](API-REFERENCE.md).

**On this page**

- [Install](#install)
- [Your first request](#your-first-request)
- [Three things to know](#three-things-to-know)
- How to: [send each verb](#send-each-http-verb) · [JSON](#send-and-read-json) · [XML, text, bytes](#send-xml-text-or-raw-bytes) ·
  [forms](#post-a-url-encoded-form) · [uploads](#upload-files) · [downloads](#download-to-a-file) ·
  [query strings](#add-query-parameters) · [headers](#set-and-read-headers) · [authentication](#authenticate) ·
  [cookies](#keep-cookies) · [timeouts](#set-timeouts) · [errors](#handle-errors) · [proxies](#use-a-proxy) ·
  [TLS](#configure-tls) · [tracing](#trace-a-request)
- [Runnable examples](#runnable-examples)
- [Where next](#where-next)

## Install

Do one of these:

- **OpenEdge 12.8.12:** put `Gallop-<version>.pl` on the PROPATH. It holds r-code that works only on that exact release.
- **Any other 12.8 or later release:** compile every `.cls` under `src/`, with `src/` on the PROPATH.
- **From a checkout:** put `src/` on the PROPATH.

## Your first request

```abl
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

var Client oClient = new Client().
var Response oResp.
var JsonObject oJson.

oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/latest")
                            :Query("base", "EUR")
                            :Build()).

if oResp:IsSuccess then
do:
    oJson = cast(oResp:AsJson(), JsonObject).
    message "Rates for" oJson:GetCharacter("date") view-as alert-box.
end.
else
    message oResp:StatusCode oResp:ReasonPhrase view-as alert-box.

oClient:Close().
```

If an https request fails with `UntrustedCertificateError`, OpenEdge's certificate store lacks the site's root certificate.
See [Configure TLS](#configure-tls).

## Three things to know

1. **A 404 or 500 is a response, not an error.** Check `IsSuccess` or `StatusCode`. Only transport, protocol and input
   problems raise errors.
2. **Create one `Client` and share it.** It keeps connections open for reuse, which saves a TCP and TLS handshake per request.
   Call `Close()` when you are done.
3. **The response body is held in memory.** Set `Client:MaxResponseSize` if you need a ceiling.

## How to

The snippets below assume this at the top of your procedure:

```abl
using Gallop.Http.*.
using Gallop.Http.Body.*.
using Gallop.Http.Cookies.*.
using Gallop.Http.Errors.*.
using Gallop.Http.Tls.*.
using Gallop.Http.Trace.*.
using Progress.Json.ObjectModel.*.

var Client oClient = new Client().
var Request oReq.
var Response oResp.
var character cUrl = "https://api.example.com/items".
```

### Send each HTTP verb

```abl
var JsonObject oJson = new JsonObject().

oReq = RequestBuilder:Get(cUrl):Build().
oReq = RequestBuilder:Post(cUrl):Json(oJson):Build().
oReq = RequestBuilder:Put(cUrl):Json(oJson):Build().
oReq = RequestBuilder:Patch(cUrl):Json(oJson):Build().
oReq = RequestBuilder:Delete(cUrl):Build().
oReq = RequestBuilder:Head(cUrl):Build().
oReq = RequestBuilder:Options(cUrl):Build().

oResp = oClient:Execute(oReq).
```

For any other method, create the request yourself: `new Request("PROPFIND", Gallop.Http.Url:Parse(cUrl))`.

### Send and read JSON

`Json` takes a `JsonObject` or a `JsonArray` and sets `Content-Type: application/json`.

```abl
var JsonObject oBody = new JsonObject().
var JsonObject oReply.

oBody:Add("title", "Hello").
oResp = oClient:Execute(RequestBuilder:Post(cUrl):Json(oBody):Build()).

if oResp:IsSuccess and oResp:Body:Size > 0 then
    oReply = cast(oResp:AsJson(), JsonObject).   /* JsonArray if the document is an array */
```

`AsJson` raises a `Progress.Json.JsonError` for an empty body, such as a 204 response, so check `Body:Size` first.

### Send XML, text or raw bytes

```abl
var longchar lcXml = "<order id='1'/>".
var ByteBuffer oBytes = new ByteBuffer().

/* text, sent as UTF-8 */
oReq = RequestBuilder:Post(cUrl):Body(lcXml, "application/xml"):Build().

/* bytes you already hold in a ByteBuffer */
oReq = RequestBuilder:Put(cUrl):Body(oBytes, "application/octet-stream"):Build().
```

To read text back, use `oResp:AsLongchar()`. `oResp:AsText()` returns a `character`, so it raises an error if the body is too
long for one (about 32 KB).

### Post a URL-encoded form

```abl
var FormData oForm = new FormData().

oForm:Add("grant_type", "client_credentials").
oForm:Add("scope", "read write").
oResp = oClient:Execute(RequestBuilder:Post(cUrl):Form(oForm):Build()).
```

### Upload files

Files are streamed from disk, so a large upload is never loaded whole.

```abl
var MultipartBody oParts = new MultipartBody().

/* one file as the whole body */
oReq = RequestBuilder:Put(cUrl):File("C:/data/big.iso", "application/octet-stream"):Build().

/* multipart/form-data: fields and files together */
oParts:AddField("description", "March invoice").
oParts:AddFile("document", "C:/data/invoice.pdf", "application/pdf").
oReq = RequestBuilder:Post(cUrl):Multipart(oParts):Build().
```

A `MultipartBody` cannot be changed once it has been sent. More in [Bodies, authentication and proxies](BODIES-AND-AUTH.md).

### Download to a file

```abl
oClient:ReadTimeout = 60.
oResp = oClient:Execute(RequestBuilder:Get(cUrl):Build()).
if oResp:IsSuccess then oResp:SaveToFile("C:/temp/download.bin").
```

### Add query parameters

`Query` percent-encodes names and values for you. A URL containing a space or control character raises `InvalidUrlError`, so
pass user input through `Query` rather than building the URL by hand.

```abl
oReq = RequestBuilder:Get(cUrl):Query("q", "nuts & bolts"):Query("page", "2"):Build().
```

### Set and read headers

```abl
var integer i.

oClient:DefaultHeaders:Set("User-Agent", "MyApp/1.0").                 /* every request */
oReq = RequestBuilder:Get(cUrl):Header("X-Request-Id", "abc"):Build(). /* this request */
oResp = oClient:Execute(oReq).

message oResp:Headers:Get("content-type").                             /* names are case-insensitive */
do i = 1 to oResp:Headers:Count:
    message oResp:Headers:NameAt(i) oResp:Headers:ValueAt(i).
end.
```

A header set on the request replaces the default of the same name.

### Authenticate

```abl
var character cToken = "my-token".

oReq = RequestBuilder:Get(cUrl):Basic("user", "secret"):Build().
oReq = RequestBuilder:Get(cUrl):Bearer(cToken):Build().
oReq = RequestBuilder:Get(cUrl):Header("X-Api-Key", "my-key"):Build().
```

A redirect to another origin drops credentials, including every header named in `Client:RedactedHeaders`. If your API key
travels in a header that is not on that list, add it:

```abl
oClient:RedactedHeaders = oClient:RedactedHeaders + ",X-My-Key".
```

### Keep cookies

Cookies are off until you assign a jar. The jar lives in memory only.

```abl
oClient:Cookies = new CookieJar().
```

### Set timeouts

```abl
oClient:ConnectTimeout = 5000.   /* milliseconds, includes the TLS handshake */
oClient:ReadTimeout    = 15.     /* seconds of silence */
oClient:TotalTimeout   = 60.     /* seconds for the whole Execute, redirects included */
```

A connect timeout raises `ConnectError`; the other two raise `TimeoutError`. `TotalTimeout` is checked between reads, so it can
overrun by one read wait, and it does not shorten a connect or interrupt sending.

### Handle errors

Put subclasses before their parents: `TlsError` is a `ConnectError`.

```abl
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get(cUrl):Build()).

    catch eSlow as TimeoutError:
        message "too slow:" eSlow:GetMessage(1).
    end catch.
    catch eTls as TlsError:
        message "TLS problem:" eTls:GetMessage(1).
    end catch.
    catch eConn as ConnectError:
        message "cannot connect:" eConn:GetMessage(1).
    end catch.
    catch eProt as ProtocolError:      /* includes decompression and size-limit errors */
        message "bad response:" eProt:GetMessage(1).
    end catch.
end.
```

The full list is in [Error classes](API-REFERENCE.md#error-classes).

### Use a proxy

```abl
oClient:Proxy = ProxyOptions:Parse("http://user:pass@proxy:3128").
oClient:Proxy:NoProxy = "localhost,.internal.example.com".
```

Only `http://` requests can go through a forward proxy. An `https://` request that the proxy applies to raises `ConnectError`;
list its host in `NoProxy` to connect directly. Reverse proxies need no configuration.

### Configure TLS

https works without any settings. To restrict the protocol or present a client certificate:

```abl
var character cPassword.

oClient:Tls:Protocols                 = "TLSv1.3".             /* default: TLS 1.2 and 1.3 */
oClient:Tls:ClientCertificate         = "C:/certs/client.pem".
oClient:Tls:ClientCertificatePassword = cPassword.
```

OpenEdge's own certificate store misses some public roots, so a valid site can still raise `UntrustedCertificateError`. To fix
that, or to trust a corporate CA, build a store and start the session with it:

```
build/make-cert-store.sh C:/certs/gallop-store my-corporate-ca.pem
_progres -q -T C:/temp -certstorepath C:/certs/gallop-store ...
```

The script needs a bash shell (Git Bash on Windows) and `openssl`. Details are in [TLS with Gallop](TLS.md).

### Trace a request

```abl
oClient:Trace = new FileTraceWriter("gallop-trace.log").
/* or, for the OpenEdge log: */
oClient:Trace = new LogManagerTraceWriter().
```

Known secret headers and query parameters are redacted, and bodies are left out. See [Debug tracing](TRACING.md) for what each
line means and how to include bodies.

## Runnable examples

These are complete procedures that call public test APIs. From a checkout on Windows, run one in Git Bash (it needs `openssl`)
with `build/example.sh examples/01-get-json.p`.

| Example | Shows |
|---|---|
| [01-get-json.p](../examples/01-get-json.p) | GET with query parameters, read JSON |
| [02-post-json.p](../examples/02-post-json.p) | POST JSON with a custom header |
| [03-download-file.p](../examples/03-download-file.p) | Download to disk |
| [04-auth-cookies-defaults.p](../examples/04-auth-cookies-defaults.p) | Basic and Bearer authentication, cookies, default headers |
| [05-errors-and-timeouts.p](../examples/05-errors-and-timeouts.p) | Timeouts and typed errors |
| [06-compression-and-trace.p](../examples/06-compression-and-trace.p) | gzip decoding and tracing |

## Where next

- [API reference](API-REFERENCE.md): every public class, method, property and default
- [Bodies, authentication and proxies](BODIES-AND-AUTH.md)
- [TLS with Gallop](TLS.md)
- [Compression](COMPRESSION.md)
- [Debug tracing](TRACING.md)
