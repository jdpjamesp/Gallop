using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientTimeoutTest:

    var private character cCrLf.
    var private FakeNetwork oNet.
    var private Client oClient.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
    end method.

    method private character Ok(pcBody as character):
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Length: " + string(length(pcBody)) + cCrLf + cCrLf + pcBody.
    end method.

    @Test.
    method public void ReadTimeoutDefaultsToThirtySecondsAndIsPassedToTheTransport():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        Assert:Equals(30, oClient:ReadTimeout).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(30, oFake:ReadTimeoutSeconds).
    end method.

    @Test.
    method public void ConfiguredReadTimeoutReachesTheTransport():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        oClient:ReadTimeout = 7.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(7, oFake:ReadTimeoutSeconds).
    end method.

    @Test.
    method public void ZeroReadTimeoutMeansNoLimit():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        oClient:ReadTimeout = 0.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(0, oFake:ReadTimeoutSeconds).
    end method.

    @Test(expected="Gallop.Http.Errors.TimeoutError").
    method public void TransportReadTimeoutSurfacesAsTimeoutError():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 10" + cCrLf + cCrLf + "12345").
        oFake:EnqueueTimeout().
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void TimedOutConnectionIsClosedAndNeverPooled():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:EnqueueTimeout().
        do on error undo, leave:
            oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                /* expected */
            end catch.
        end.
        Assert:Equals(1, oFake:CloseCount).
        Assert:Equals(0, oClient:Pool:IdleCount).
    end method.

    @Test.
    method public void TimeoutIsNotRetriedOnAnotherConnection():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var logical lTimedOut.
        oF1 = oNet:Add().
        oF2 = oNet:Add().
        oF1:Enqueue(Ok("first")).
        oF1:EnqueueTimeout().          /* the reused connection times out on request 2 */
        oF2:Enqueue(Ok("never")).
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        do on error undo, leave:
            oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                lTimedOut = (e:GetClass():TypeName = "Gallop.Http.Errors.TimeoutError").
            end catch.
        end.
        Assert:IsTrue(lTimedOut).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test(expected="Gallop.Http.Errors.TimeoutError").
    method public void TotalTimeoutStopsASlowTrickle():
        var FakeTransport oFake.
        var integer i.
        oFake = oNet:Add().
        oFake:ReadDelaySeconds = 0.4.
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 20" + cCrLf + cCrLf).
        do i = 1 to 20:
            oFake:Enqueue("x").         /* one byte per read, each taking 0.4 s */
        end.
        oClient:TotalTimeout = 1.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void TotalTimeoutCapsThePerReadTimeout():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("a")).
        oClient:ReadTimeout = 30.
        oClient:TotalTimeout = 5.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsTrue(oFake:ReadTimeoutSeconds <= 5 and oFake:ReadTimeoutSeconds > 0).
    end method.

    @Test.
    method public void TotalTimeoutAlsoCoversRedirectChains():
        var FakeTransport oFake.
        var integer i.
        var logical lTimedOut.
        oFake = oNet:Add().
        oFake:ReadDelaySeconds = 0.6.
        do i = 1 to 6:
            oFake:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: /n" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        end.
        oClient:TotalTimeout = 2.
        do on error undo, leave:
            oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                lTimedOut = (e:GetClass():TypeName = "Gallop.Http.Errors.TimeoutError").
            end catch.
        end.
        Assert:IsTrue(lTimedOut).
    end method.

end class.
