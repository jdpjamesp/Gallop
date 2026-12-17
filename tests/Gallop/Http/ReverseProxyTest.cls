/* Behaviour behind reverse proxies / load balancers (nginx, HAProxy, Apache, Traefik, cloud LBs), scripted over the
   fake network. See the "Reverse-proxy compatibility" checklist in PLAN.md. */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ReverseProxyTest:

    define private variable cCrLf   as character   no-undo.
    define private variable oNet    as FakeNetwork no-undo.
    define private variable oClient as Client      no-undo.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
    end method.

    method private character Ok(pcBody as character):
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Length: " + string(length(pcBody)) + cCrLf + cCrLf + pcBody.
    end method.

    method private character Moved(piCode as integer, pcLocation as character):
        return "HTTP/1.1 " + string(piCode) + " Moved" + cCrLf + "Location: " + pcLocation + cCrLf + "Content-Length: 0" + cCrLf + cCrLf.
    end method.

    method private Response Get(pcUrl as character):
        return oClient:Execute(RequestBuilder:Get(pcUrl):Build()).
    end method.

    /* ---- proxy error pages are responses, not exceptions ---- */

    @Test.
    method public void Gateway502WithAnHtmlPageIsAResponse():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 502 Bad Gateway" + cCrLf + "Server: nginx" + cCrLf + "Content-Type: text/html" + cCrLf +
                      "Content-Length: 30" + cCrLf + "Connection: close" + cCrLf + cCrLf + "<html><h1>502 Bad Gateway</h1>").
        oResp = Get("http://app.example.com/api").
        Assert:Equals(502, oResp:StatusCode).
        Assert:IsFalse(oResp:IsSuccess).
        Assert:IsTrue(index(oResp:AsText(), "502 Bad Gateway") > 0).
        Assert:Equals("nginx", oResp:Headers:Get("Server")).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void Service503WithRetryAfterKeepsItsHeadersAndTheConnectionIsReusable():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 503 Service Unavailable" + cCrLf + "Retry-After: 120" + cCrLf + "Content-Length: 4" + cCrLf + cCrLf + "busy").
        oFake:Enqueue(Ok("fine")).
        oResp = Get("http://app.example.com/api").
        Assert:Equals(503, oResp:StatusCode).
        Assert:Equals("120", oResp:Headers:Get("Retry-After")).
        Assert:Equals("fine", Get("http://app.example.com/api"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test.
    method public void Gateway504ChunkedErrorPageIsDecoded():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 504 Gateway Timeout" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf +
                      "7" + cCrLf + "timeout" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:Equals("timeout", Get("http://app.example.com/"):AsText()).
    end method.

    /* ---- Via / X-Forwarded-* and every other header survive ---- */

    @Test.
    method public void ForwardedHeadersAreSentVerbatimAndProxyResponseHeadersAreKept():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Via: 1.1 varnish, 1.1 haproxy" + cCrLf + "X-Cache: HIT" + cCrLf +
                      "X-Served-By: cache-fra-1" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf + "ok").
        oResp = oClient:Execute(RequestBuilder:Get("http://app.example.com/")
                                    :Header("X-Forwarded-For", "203.0.113.7")
                                    :Header("X-Forwarded-Proto", "https")
                                    :Header("X-Real-IP", "203.0.113.7"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "X-Forwarded-For: 203.0.113.7" + cCrLf) > 0).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "X-Forwarded-Proto: https" + cCrLf) > 0).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "X-Real-IP: 203.0.113.7" + cCrLf) > 0).
        Assert:Equals("1.1 varnish, 1.1 haproxy", oResp:Headers:Get("Via")).
        Assert:Equals("HIT", oResp:Headers:Get("X-Cache")).
        Assert:Equals("cache-fra-1", oResp:Headers:Get("X-Served-By")).
    end method.

    /* ---- Expect: 100-continue ---- */

    @Test.
    method public void ExpectContinueIsSentAsGivenAndTheInterim100IsSkipped():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 100 Continue" + cCrLf + cCrLf).
        oFake:Enqueue("HTTP/1.1 201 Created" + cCrLf + "Content-Length: 3" + cCrLf + cCrLf + "yes").
        oResp = oClient:Execute(RequestBuilder:Post("http://app.example.com/upload")
                                    :Header("Expect", "100-continue")
                                    :Body("payload", "text/plain"):Build()).
        Assert:Equals(201, oResp:StatusCode).
        Assert:Equals("yes", oResp:AsText()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Expect: 100-continue" + cCrLf) > 0).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "payload") > 0).
    end method.

    @Test.
    method public void A417ExpectationFailedIsAnOrdinaryResponse():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 417 Expectation Failed" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        Assert:Equals(417, oClient:Execute(RequestBuilder:Post("http://app.example.com/u"):Header("Expect", "100-continue"):Body("x", "text/plain"):Build()):StatusCode).
    end method.

    /* ---- Host, path prefixes and redirects ---- */

    @Test.
    method public void HostHeaderCarriesThePublicNameAndNonDefaultPort():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        Get("http://api.example.com:8080/app/v1/items?x=1").
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "GET /app/v1/items?x=1 HTTP/1.1" + cCrLf) > 0).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Host: api.example.com:8080" + cCrLf) > 0).
    end method.

    @Test.
    method public void RelativeLocationUnderAPathPrefixResolvesAgainstThePrefix():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Moved(302, "login")).
        oFake:Enqueue(Ok("login page")).
        oResp = Get("http://example.com/app/start").
        Assert:Equals("/app/login", oResp:Url:PathAndQuery).
    end method.

    @Test.
    method public void ParentRelativeAndQueryOnlyLocationsResolve():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Moved(301, "../other/page?x=1")).
        oFake:Enqueue(Moved(302, "?page=2")).
        oFake:Enqueue(Ok("done")).
        oResp = Get("http://example.com/app/a/b").
        Assert:Equals("/app/other/page?page=2", oResp:Url:PathAndQuery).
    end method.

    @Test.
    method public void SchemeRelativeLocationKeepsTheScheme():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Moved(302, "//cdn.example.net/asset")).
        oF2:Enqueue(Ok("asset")).
        Get("http://example.com/").
        Assert:Equals("cdn.example.net", oF2:Host).
        Assert:IsFalse(oF2:Secure).
    end method.

    @Test.
    method public void ProxyRewrittenAbsoluteLocationOnAnotherHostDropsCredentials():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Moved(301, "http://internal-backend.local:9000/app/x")).
        oF2:Enqueue(Ok("y")).
        oClient:Execute(RequestBuilder:Get("http://public.example.com/app/x"):Header("Authorization", "Bearer t"):Build()).
        Assert:Equals("internal-backend.local", oF2:Host).
        Assert:Equals(9000, oF2:Port).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "Authorization") > 0).
    end method.

    @Test.
    method public void HttpsToHttpRedirectIsFollowedWithoutCredentials():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Moved(302, "http://example.com/plain")).
        oF2:Enqueue(Ok("plain")).
        oClient:Execute(RequestBuilder:Get("https://example.com/secure"):Header("Authorization", "Bearer t"):Build()).
        Assert:IsTrue(oF1:Secure).
        Assert:IsFalse(oF2:Secure).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "Authorization") > 0).
    end method.

    /* ---- bodies and framing proxies produce ---- */

    @Test.
    method public void Http10CloseDelimitedResponseFromAnOldProxyIsRead():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.0 200 OK" + cCrLf + "Server: squid" + cCrLf + cCrLf + "old school body").
        Assert:Equals("old school body", Get("http://example.com/"):AsText()).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void Status204And304HaveNoBodyAndKeepTheConnection():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 204 No Content" + cCrLf + "X-Trace: a" + cCrLf + cCrLf).
        oFake:Enqueue("HTTP/1.1 304 Not Modified" + cCrLf + "ETag: ~"v1~"" + cCrLf + cCrLf).
        oFake:Enqueue(Ok("after")).
        Assert:Equals(204, Get("http://example.com/a"):StatusCode).
        Assert:Equals(304, Get("http://example.com/b"):StatusCode).
        Assert:Equals("after", Get("http://example.com/c"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test.
    method public void ChunkedWithTrailersFromAProxyIsReusableAndTrailersAreHeaders():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + "Content-Length: 999" + cCrLf + cCrLf +
                      "5" + cCrLf + "hello" + cCrLf + "0" + cCrLf + "X-Checksum: abc" + cCrLf + cCrLf).
        oFake:Enqueue(Ok("next")).
        oResp = Get("http://example.com/a").
        Assert:Equals("hello", oResp:AsText()).
        Assert:Equals("abc", oResp:Headers:Get("X-Checksum")).
        Assert:Equals("next", Get("http://example.com/b"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test.
    method public void ProxyClosingAnIdleKeepAliveSocketIsInvisibleToIdempotentRequests():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Ok("first")).                 /* then EOF: the proxy closed the idle connection */
        oF2:Enqueue(Ok("second")).
        Assert:Equals("first", Get("http://example.com/a"):AsText()).
        Assert:Equals("second", Get("http://example.com/b"):AsText()).
        Assert:Equals(2, oNet:CreatedCount).
    end method.

end class.
