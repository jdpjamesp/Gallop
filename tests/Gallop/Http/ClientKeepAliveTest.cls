using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientKeepAliveTest:

    var private character cCrLf.
    var private FakeNetwork oNet.

    @Setup.
    method public void Setup():
        cCrLf = chr(13) + chr(10).
        oNet  = new FakeNetwork().
    end method.

    method private character Ok(pcBody as character):
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Length: " + string(length(pcBody)) + cCrLf + cCrLf + pcBody.
    end method.

    method private Response Get(poClient as Client, pcUrl as character):
        return poClient:Execute(RequestBuilder:Get(pcUrl):Build()).
    end method.

    @Test.
    method public void SequentialRequestsShareOneConnection():
        var FakeTransport oFake.
        var Client oClient.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("one")).
        oFake:Enqueue(Ok("two")).
        oClient = new Client(oNet).
        Assert:Equals("one", Get(oClient, "http://example.com/a"):AsText()).
        Assert:IsTrue(oFake:IsOpen).
        Assert:Equals("two", Get(oClient, "http://example.com/b"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
        Assert:Equals(1, oFake:ConnectCount).
        Assert:Equals(0, oFake:CloseCount).
        Assert:IsFalse(index(oFake:Sent:AsCharacter(), "Connection: close") > 0).
    end method.

    @Test.
    method public void ConnectionCloseResponseIsNotReused():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var Client oClient.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Connection: close" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "a").
        oF2:Enqueue(Ok("b")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        Assert:Equals(1, oF1:CloseCount).
        Assert:Equals("b", Get(oClient, "http://example.com/"):AsText()).
        Assert:Equals(2, oNet:CreatedCount).
    end method.

    @Test.
    method public void KeepAliveDisabledSendsConnectionCloseAndNeverPools():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var Client oClient.
        oF1 = oNet:Add(). oF2 = oNet:Add().
        oF1:Enqueue(Ok("a")).
        oF2:Enqueue(Ok("b")).
        oClient = new Client(oNet).
        oClient:KeepAlive = false.
        Get(oClient, "http://example.com/").
        Get(oClient, "http://example.com/").
        Assert:IsTrue(index(oF1:Sent:AsCharacter(), "Connection: close") > 0).
        Assert:Equals(1, oF1:CloseCount).
        Assert:Equals(2, oNet:CreatedCount).
    end method.

    @Test.
    method public void RequestAskingForConnectionCloseIsNotPooled():
        var FakeTransport oFake.
        var Client oClient.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        oClient = new Client(oNet).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("Connection", "close"):Build()).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void DifferentHostsUseDifferentConnections():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var Client oClient.
        oF1 = oNet:Add(). oF2 = oNet:Add().
        oF1:Enqueue(Ok("a")).
        oF2:Enqueue(Ok("b")).
        oClient = new Client(oNet).
        Get(oClient, "http://one.example.com/").
        Get(oClient, "http://two.example.com/").
        Assert:Equals("one.example.com", oF1:Host).
        Assert:Equals("two.example.com", oF2:Host).
        Assert:Equals(0, oF1:CloseCount).
        Assert:Equals(0, oF2:CloseCount).
    end method.

    @Test.
    method public void StaleIdleConnectionIsRetriedOnAFreshOneForGet():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var Client oClient.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Ok("first")).      /* then the server "closes" it: next read is EOF */
        oF2:Enqueue(Ok("second")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        Assert:Equals("second", Get(oClient, "http://example.com/"):AsText()).
        Assert:Equals(2, oNet:CreatedCount).
        Assert:Equals(1, oF1:CloseCount).
    end method.

    @Test.
    method public void ALocalRequestErrorDoesNotCloseHealthyPooledConnections():
        var FakeTransport oF1.
        var Client oClient.
        var logical lThrown.
        oF1 = oNet:Add().
        oF1:Enqueue(Ok("first")).
        oF1:Enqueue(Ok("third")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        do on error undo, leave:
            oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("X-Bad", "a" + chr(10) + "b"):Build()).
            catch e as Progress.Lang.Error:
                lThrown = type-of(e, Gallop.Http.Errors.InvalidRequestError).
            end catch.
        end.
        Assert:IsTrue(lThrown).
        Assert:Equals(0, oF1:CloseCount).
        Assert:Equals("third", Get(oClient, "http://example.com/"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void StaleConnectionIsNotRetriedForPost():
        var FakeTransport oF1.
        var Client oClient.
        oF1 = oNet:Add().
        oNet:Add():Enqueue(Ok("never used")).
        oF1:Enqueue(Ok("first")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        oClient:Execute(RequestBuilder:Post("http://example.com/"):Body("x", "text/plain"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FreshConnectionThatClosesImmediatelyIsNotRetried():
        var Client oClient.
        oNet:Add().      /* nothing queued: EOF straight away */
        oNet:Add():Enqueue(Ok("never used")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
    end method.

    @Test.
    method public void BrokenResponseClosesTheConnectionInsteadOfPoolingIt():
        var FakeTransport oFake.
        var Client oClient.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 50" + cCrLf + cCrLf + "short").
        oClient = new Client(oNet).
        do on error undo, leave:
            Get(oClient, "http://example.com/").
            catch e as Progress.Lang.Error:
                /* expected */
            end catch.
        end.
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void DisposeClosesIdleConnections():
        var FakeTransport oFake.
        var Client oClient.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        Assert:IsTrue(oFake:IsOpen).
        oClient:Close().
        Assert:IsFalse(oFake:IsOpen).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void ConnectionIsNotReusedPastTheServersKeepAliveTimeout():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var Client oClient.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=1" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "a").
        oF2:Enqueue(Ok("b")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        pause 1 no-message.                       /* the proxy would have closed it by now */
        Assert:Equals("b", Get(oClient, "http://example.com/"):AsText()).
        Assert:Equals(2, oNet:CreatedCount).
        Assert:Equals(1, oF1:CloseCount).
    end method.

    @Test.
    method public void ConnectionWithAGenerousKeepAliveTimeoutIsReused():
        var FakeTransport oF1.
        var Client oClient.
        oF1 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=60, max=100" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "a").
        oF1:Enqueue(Ok("b")).
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        Assert:Equals("b", Get(oClient, "http://example.com/"):AsText()).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test.
    method public void KeepAliveMaxOfOneClosesInsteadOfPooling():
        var FakeTransport oF1.
        var Client oClient.
        oF1 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=60, max=1" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "a").
        oClient = new Client(oNet).
        Get(oClient, "http://example.com/").
        Assert:Equals(1, oF1:CloseCount).
        Assert:Equals(0, oClient:Pool:IdleCount).
    end method.

end class.
