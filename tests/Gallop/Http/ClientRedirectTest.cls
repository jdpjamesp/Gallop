using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientRedirectTest:

    define private variable cCrLf   as character   no-undo.
    define private variable oNet    as FakeNetwork no-undo.
    define private variable oClient as Client      no-undo.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
    end method.

    method private character Redirect(piCode as integer, pcLocation as character):
        return "HTTP/1.1 " + string(piCode) + " Redirect" + cCrLf + "Location: " + pcLocation + cCrLf +
               "Content-Length: 5" + cCrLf + cCrLf + "moved".
    end method.

    method private character Ok(pcBody as character):
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Length: " + string(length(pcBody)) + cCrLf + cCrLf + pcBody.
    end method.

    /* the n-th request line sent on a fake (1-based): lines ending in " HTTP/1.1" */
    method private character RequestLine(poFake as FakeTransport, piN as integer):
        define variable cSent  as character no-undo.
        define variable iPos   as integer   no-undo.
        define variable iStart as integer   no-undo.
        define variable iVerb  as integer   no-undo.
        define variable i      as integer   no-undo.
        cSent = poFake:Sent:AsCharacter().
        do i = 1 to piN:
            iPos = index(cSent, " HTTP/1.1" + cCrLf, iPos + 1).
        end.
        /* the line starts at the last HTTP verb before the " HTTP/1.1" marker (a body may precede it) */
        do i = 1 to 7:
            iVerb = r-index(substring(cSent, 1, iPos), entry(i, "GET ,POST ,PUT ,HEAD ,DELETE ,PATCH ,OPTIONS ")).
            iStart = maximum(iStart, iVerb).
        end.
        return substring(cSent, iStart, iPos + 9 - iStart).
    end method.

    method private integer CountOf(pcHaystack as character, pcNeedle as character):
        define variable iPos   as integer no-undo.
        define variable iCount as integer no-undo.
        iPos = index(pcHaystack, pcNeedle).
        do while iPos > 0:
            iCount = iCount + 1.
            iPos = index(pcHaystack, pcNeedle, iPos + 1).
        end.
        return iCount.
    end method.

    @Test.
    method public void Follows302WithAGetAndReportsTheFinalUrl():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "/landing")).
        oFake:Enqueue(Ok("arrived")).
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/start"):Build()).
        Assert:Equals("arrived", oResp:AsText()).
        Assert:Equals("/landing", oResp:Url:PathAndQuery).
        Assert:Equals("GET /start HTTP/1.1", RequestLine(oFake, 1)).
        Assert:Equals("GET /landing HTTP/1.1", RequestLine(oFake, 2)).
        Assert:Equals(1, oNet:CreatedCount).      /* same host: connection reused */
    end method.

    @Test.
    method public void Redirect301And302TurnPostIntoGetWithoutBody():
        define variable oFake as FakeTransport no-undo.
        define variable cSent as character     no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(301, "/there")).
        oFake:Enqueue(Ok("ok")).
        oClient:Execute(RequestBuilder:Post("http://example.com/form"):Body("payload", "text/plain"):Build()).
        Assert:Equals("POST /form HTTP/1.1", RequestLine(oFake, 1)).
        Assert:Equals("GET /there HTTP/1.1", RequestLine(oFake, 2)).
        cSent = substring(oFake:Sent:AsCharacter(), index(oFake:Sent:AsCharacter(), "GET /there")).
        Assert:IsFalse(index(cSent, "Content-Type") > 0).
        Assert:IsFalse(index(cSent, "Content-Length") > 0).
        Assert:IsFalse(index(cSent, "payload") > 0).
    end method.

    @Test.
    method public void Redirect303BecomesGetButHeadStaysHead():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(303, "/a")).
        oFake:Enqueue(Ok("x")).
        oFake:Enqueue("HTTP/1.1 303 See Other" + cCrLf + "Location: /b" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf).   /* HEAD: no body */
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf).
        oClient:Execute(RequestBuilder:Put("http://example.com/p"):Body("d", "text/plain"):Build()).
        Assert:Equals("GET /a HTTP/1.1", RequestLine(oFake, 2)).
        oClient:Execute(RequestBuilder:Head("http://example.com/h"):Build()).
        Assert:Equals("HEAD /b HTTP/1.1", RequestLine(oFake, 4)).
    end method.

    @Test.
    method public void Redirect307And308KeepMethodAndBody():
        define variable oFake as FakeTransport no-undo.
        define variable cSent as character     no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(307, "/again")).
        oFake:Enqueue(Redirect(308, "/and-again")).
        oFake:Enqueue(Ok("done")).
        oClient:Execute(RequestBuilder:Post("http://example.com/start"):Body("keepme", "text/plain"):Build()).
        cSent = oFake:Sent:AsCharacter().
        Assert:IsTrue(index(cSent, "POST /again HTTP/1.1") > 0).
        Assert:IsTrue(index(cSent, "POST /and-again HTTP/1.1") > 0).
        /* body was sent three times */
        Assert:Equals(3, CountOf(cSent, "keepme")).
    end method.

    @Test.
    method public void CrossOriginRedirectDropsCredentialsAndUsesANewConnection():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Redirect(302, "http://other.example.org:8081/x")).
        oF2:Enqueue(Ok("y")).
        oClient:Execute(RequestBuilder:Get("http://example.com/")
                            :Header("Authorization", "Bearer secret")
                            :Header("Cookie", "a=b")
                            :Header("X-Keep", "1"):Build()).
        Assert:IsTrue(index(oF1:Sent:AsCharacter(), "Authorization: Bearer secret") > 0).
        Assert:Equals("other.example.org", oF2:Host).
        Assert:Equals(8081, oF2:Port).
        Assert:IsTrue(index(oF2:Sent:AsCharacter(), "Host: other.example.org:8081") > 0).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "Authorization") > 0).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "Cookie") > 0).
        Assert:IsTrue(index(oF2:Sent:AsCharacter(), "X-Keep: 1") > 0).
    end method.

    @Test.
    method public void CrossOriginRedirectDropsApiKeyHeadersAndDefaultHeaderCredentials():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Redirect(302, "http://other.example.org/x")).
        oF2:Enqueue(Ok("y")).
        oClient:DefaultHeaders:Add("X-Api-Key", "topsecret").
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("DB-Api-Key", "k2"):Header("X-Keep", "1"):Build()).
        Assert:IsTrue(index(oF1:Sent:AsCharacter(), "X-Api-Key: topsecret") > 0).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "topsecret") > 0).
        Assert:IsFalse(index(oF2:Sent:AsCharacter(), "k2") > 0).
        Assert:IsTrue(index(oF2:Sent:AsCharacter(), "X-Keep: 1") > 0).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RedirectLocationWithALineBreakIsRefusedNotInjected():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "/x" + chr(10) + "X-Injected: 1")).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void SameOriginRedirectKeepsCredentials():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "/next")).
        oFake:Enqueue(Ok("y")).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("Authorization", "Bearer secret"):Build()).
        Assert:Equals(2, CountOf(oFake:Sent:AsCharacter(), "Authorization: Bearer secret")).
    end method.

    @Test(expected="Gallop.Http.Errors.TooManyRedirectsError").
    method public void RedirectLoopStopsAtMaxRedirects():
        define variable oFake as FakeTransport no-undo.
        define variable i     as integer       no-undo.
        oFake = oNet:Add().
        do i = 1 to 20:
            oFake:Enqueue(Redirect(302, "/loop")).
        end.
        oClient:MaxRedirects = 5.
        oClient:Execute(RequestBuilder:Get("http://example.com/loop"):Build()).
    end method.

    @Test.
    method public void ExactlyMaxRedirectsIsAllowed():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "/1")).
        oFake:Enqueue(Redirect(302, "/2")).
        oFake:Enqueue(Ok("end")).
        oClient:MaxRedirects = 2.
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("end", oResp:AsText()).
    end method.

    @Test.
    method public void FollowRedirectsCanBeSwitchedOff():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "/elsewhere")).
        oClient:FollowRedirects = false.
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(302, oResp:StatusCode).
        Assert:Equals("/elsewhere", oResp:Headers:Get("Location")).
    end method.

    @Test.
    method public void RedirectWithoutLocationIsReturnedAsIs():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(302, oResp:StatusCode).
    end method.

    @Test.
    method public void NotModifiedAndMultipleChoicesAreNotFollowed():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(300, "/x")).
        oFake:Enqueue("HTTP/1.1 304 Not Modified" + cCrLf + "Location: /y" + cCrLf + cCrLf).
        Assert:Equals(300, oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()):StatusCode).
        Assert:Equals(304, oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()):StatusCode).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void UnsupportedRedirectTargetSchemeIsAnError():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Redirect(302, "ftp://example.com/file")).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

end class.
