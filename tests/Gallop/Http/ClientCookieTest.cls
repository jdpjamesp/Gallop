using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Cookies.CookieJar.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientCookieTest:

    var private character cCrLf.
    var private FakeNetwork oNet.
    var private Client oClient.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
    end method.

    method private character Ok(pcExtraHeaders as character):
        return "HTTP/1.1 200 OK" + cCrLf + pcExtraHeaders + "Content-Length: 0" + cCrLf + cCrLf.
    end method.

    method private void Get(pcUrl as character):
        oClient:Execute(RequestBuilder:Get(pcUrl):Build()).
    end method.

    method private integer CountOf(pcHaystack as character, pcNeedle as character):
        var integer iPos.
        var integer iCount.
        iPos = index(pcHaystack, pcNeedle).
        do while iPos > 0:
            iCount = iCount + 1.
            iPos = index(pcHaystack, pcNeedle, iPos + 1).
        end.
        return iCount.
    end method.

    @Test.
    method public void CookiesAreNotKeptUnlessAJarIsConfigured():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("Set-Cookie: sid=1" + cCrLf)).
        oFake:Enqueue(Ok("")).
        Get("http://example.com/").
        Get("http://example.com/").
        Assert:Equals(0, CountOf(oFake:Sent:AsCharacter(), "Cookie:")).
    end method.

    @Test.
    method public void JarCookieIsSentOnLaterRequests():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("Set-Cookie: sid=abc; Path=/" + cCrLf + "Set-Cookie: theme=dark" + cCrLf)).
        oFake:Enqueue(Ok("")).
        oClient:Cookies = new CookieJar().
        Get("http://example.com/login").
        Get("http://example.com/profile").
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Cookie: sid=abc; theme=dark")).
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Cookie:")).    /* none on the first request */
    end method.

    @Test.
    method public void CookieSetByARedirectIsSentOnTheNextHop():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: /home" + cCrLf + "Set-Cookie: session=xyz; Path=/" + cCrLf +
                      "Content-Length: 0" + cCrLf + cCrLf).
        oFake:Enqueue(Ok("")).
        oClient:Cookies = new CookieJar().
        Get("http://example.com/login").
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Cookie: session=xyz")).
    end method.

    @Test.
    method public void CookiesAreNotSentToOtherHosts():
        var FakeTransport oF1.
        var FakeTransport oF2.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Ok("Set-Cookie: sid=1" + cCrLf)).
        oF2:Enqueue(Ok("")).
        oClient:Cookies = new CookieJar().
        Get("http://one.example.com/").
        Get("http://two.example.org/").
        Assert:Equals(0, CountOf(oF2:Sent:AsCharacter(), "Cookie:")).
    end method.

    @Test.
    method public void ACookieHeaderSetByTheCallerIsLeftAlone():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("Set-Cookie: sid=1" + cCrLf)).
        oFake:Enqueue(Ok("")).
        oClient:Cookies = new CookieJar().
        Get("http://example.com/").
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("Cookie", "mine=1"):Build()).
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Cookie: mine=1")).
        Assert:Equals(0, CountOf(oFake:Sent:AsCharacter(), "sid=1")).
    end method.

    @Test.
    method public void TheCallersRequestIsNotModifiedByTheJar():
        var FakeTransport oFake.
        var Gallop.Http.Request oReq.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("Set-Cookie: sid=1" + cCrLf)).
        oFake:Enqueue(Ok("")).
        oClient:Cookies = new CookieJar().
        Get("http://example.com/").
        oReq = RequestBuilder:Get("http://example.com/"):Build().
        oClient:Execute(oReq).
        Assert:IsFalse(oReq:Headers:Has("Cookie")).
    end method.

    @Test.
    method public void DefaultHeadersAreAddedUnlessTheRequestSetsThem():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("")).
        oFake:Enqueue(Ok("")).
        oClient:DefaultHeaders:Set("X-Api-Key", "k1").
        oClient:DefaultHeaders:Set("Accept", "application/json").
        Get("http://example.com/a").
        oClient:Execute(RequestBuilder:Get("http://example.com/b"):Header("Accept", "text/plain"):Build()).
        Assert:Equals(2, CountOf(oFake:Sent:AsCharacter(), "X-Api-Key: k1")).
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Accept: application/json")).
        Assert:Equals(1, CountOf(oFake:Sent:AsCharacter(), "Accept: text/plain")).
    end method.

    @Test.
    method public void DefaultAuthorizationIsNotLeakedToAnotherOriginByARedirect():
        var FakeTransport oF1.
        var FakeTransport oF2.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: http://elsewhere.org/" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oF2:Enqueue(Ok("")).
        oClient:DefaultHeaders:Set("Authorization", "Bearer secret").
        Get("http://example.com/").
        Assert:Equals(1, CountOf(oF1:Sent:AsCharacter(), "Authorization: Bearer secret")).
        Assert:Equals(0, CountOf(oF2:Sent:AsCharacter(), "Authorization")).
    end method.

end class.
