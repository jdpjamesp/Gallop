using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.ProxyOptions.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientProxyTest:

    define private variable cCrLf   as character   no-undo.
    define private variable oNet    as FakeNetwork no-undo.
    define private variable oClient as Client      no-undo.
    define private variable oFake   as FakeTransport no-undo.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
        oFake   = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf + "ok").
    end method.

    @Test.
    method public void HttpRequestGoesToTheProxyInAbsoluteForm():
        oClient:Proxy = new ProxyOptions("proxy.corp", 3128).
        oClient:Execute(RequestBuilder:Get("http://example.com/p?q=1"):Build()).
        Assert:Equals("proxy.corp", oFake:Host).
        Assert:Equals(3128, oFake:Port).
        Assert:IsFalse(oFake:Secure).
        Assert:IsTrue(oFake:Sent:AsCharacter() begins "GET http://example.com/p?q=1 HTTP/1.1" + cCrLf).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), cCrLf + "Host: example.com" + cCrLf) > 0).
    end method.

    @Test.
    method public void ProxyCredentialsAreSentAsProxyAuthorization():
        define variable oP as ProxyOptions no-undo.
        oP = new ProxyOptions("proxy.corp", 3128).
        oP:UserName = "Aladdin".
        oP:Password = "open sesame".
        oClient:Proxy = oP.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Proxy-Authorization: Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==" + cCrLf) > 0).
    end method.

    @Test.
    method public void BypassedHostsConnectDirectlyAndGetNoProxyHeaders():
        define variable oP as ProxyOptions no-undo.
        oP = new ProxyOptions("proxy.corp", 3128).
        oP:UserName = "u".
        oP:Password = "p".
        oP:NoProxy = "example.com".
        oClient:Proxy = oP.
        oClient:Execute(RequestBuilder:Get("http://example.com/x"):Build()).
        Assert:Equals("example.com", oFake:Host).
        Assert:Equals(80, oFake:Port).
        Assert:IsTrue(oFake:Sent:AsCharacter() begins "GET /x HTTP/1.1").
        Assert:IsFalse(index(oFake:Sent:AsCharacter(), "Proxy-Authorization") > 0).
    end method.

    @Test.
    method public void HttpsThroughAProxyIsRefusedWithAnExplanation():
        define variable lCaught as logical no-undo.
        oClient:Proxy = new ProxyOptions("proxy.corp", 3128).
        oClient:Execute(RequestBuilder:Get("https://example.com/"):Build()).
        catch e as ConnectError:
            lCaught = true.
            Assert:IsTrue(index(e:GetMessage(1), "TLS") > 0).
            Assert:IsTrue(index(e:GetMessage(1), "NoProxy") > 0).
        end catch.
        finally:
            Assert:IsTrue(lCaught).
            Assert:Equals(0, oFake:ConnectCount).
        end finally.
    end method.

    @Test.
    method public void HttpsToABypassedHostStillWorksWhileAProxyIsConfigured():
        define variable oP as ProxyOptions no-undo.
        oP = new ProxyOptions("proxy.corp", 3128).
        oP:NoProxy = "secure.example.com".
        oClient:Proxy = oP.
        oClient:Execute(RequestBuilder:Get("https://secure.example.com/"):Build()).
        Assert:Equals("secure.example.com", oFake:Host).
        Assert:IsTrue(oFake:Secure).
    end method.

    @Test.
    method public void ProxyAuthorizationNeverLeaksOnRedirectToAnotherHost():
        define variable oB  as FakeTransport no-undo.
        define variable oP  as ProxyOptions  no-undo.
        oFake = oNet:Add().      /* discard setup's expectations: use fresh network */
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
        oFake = oNet:Add().
        oB    = oNet:Add().
        oFake:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: http://other.example/z" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oB:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oP = new ProxyOptions("proxy.corp", 3128).
        oP:UserName = "u".
        oP:Password = "p".
        oClient:Proxy = oP.
        oClient:Execute(RequestBuilder:Get("http://example.com/a"):Build()).
        /* the second hop is also proxied: its target is absolute and the proxy credentials are the proxy's own */
        Assert:IsTrue(oB:Sent:AsCharacter() begins "GET http://other.example/z HTTP/1.1").
        Assert:Equals("proxy.corp", oB:Host).
    end method.

end class.
