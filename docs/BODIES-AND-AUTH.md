# Bodies, authentication and proxies

```abl
/* JSON */      RequestBuilder:Post(url):Json(oJsonObject):Build()
/* form */      RequestBuilder:Post(url):Form(oFormData:Add("q", "a b")):Build()
/* multipart */ RequestBuilder:Post(url):Multipart(oMultipart:AddField("t", "x"):AddFile("doc", "C:/f.pdf", "application/pdf")):Build()
/* big file */  RequestBuilder:Put(url):File("C:/big.iso", "application/octet-stream"):Build()
/* auth */      RequestBuilder:Get(url):Basic("user", "password"):Build()   /  :Bearer(token)
/* query */     RequestBuilder:Get(url):Query("q", "a b&c"):Build()         /* percent-encoded */
```

- `Json`, `Form` and `Body` build the body in memory. **`File` and `Multipart` stream from disk** in `ReadBufferSize`
  chunks (the file is never loaded whole and no file handle stays open). The length is known up front, so they send
  `Content-Length`. Redirects 307/308 replay a streamed body; 301/302/303 drop it as the RFC says.
- A `Content-Type` you set yourself always wins over the one implied by the body.
- Multipart names and file names may not contain quotes or line breaks (header injection).

## Headers are never dropped
Every header you set is sent verbatim (name case, order and duplicates preserved); only CR/LF injection is refused.
Gallop adds just `Host`, `Content-Length`, `Connection`, and defaults for `User-Agent`, `Accept`, `Accept-Encoding`
that your own values replace. Every response header is kept on `Response:Headers`, repeated ones included
(`Get` joins them with ", "; walk `NameAt`/`ValueAt` to see each).

## Proxies
`client:Proxy = ProxyOptions:Parse("http://user:pass@proxy:3128")` (or `new ProxyOptions(host, port)` with `UserName`,
`Password`, `NoProxy`). Plain `http://` requests go to the proxy in absolute form with `Proxy-Authorization`.
**`https://` through a forward proxy is not possible** from OpenEdge: its sockets cannot start TLS on a CONNECT
tunnel, and the `-proxyhost` socket parameters are ignored. Gallop raises a `ConnectError` saying so; list the host in
`NoProxy` to connect directly (e.g. when it is reachable without the proxy). **Reverse proxies need nothing special**:
point the URL at them.
