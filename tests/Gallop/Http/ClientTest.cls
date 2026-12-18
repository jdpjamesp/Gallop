using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientTest:

    var private character cCrLf.

    constructor public ClientTest():
        cCrLf = chr(13) + chr(10).
    end constructor.

    @Test.
    method public void GetSendsRequestAndReturnsParsedResponse():
        var FakeTransport oFake = new FakeTransport().
        var Client oClient.
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Type: text/plain" + cCrLf +
                      "Content-Length: 5" + cCrLf + cCrLf + "hello").
        oClient = new Client(oFake).
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com:8080/greet"):Build()).

        Assert:Equals("example.com", oFake:Host).
        Assert:Equals(8080, oFake:Port).
        Assert:IsFalse(oFake:Secure).
        Assert:IsTrue(oFake:Sent:AsCharacter() begins "GET /greet HTTP/1.1" + cCrLf).
        Assert:Equals(200, oResp:StatusCode).
        Assert:IsTrue(oResp:IsSuccess).
        Assert:Equals("text/plain", oResp:Headers:Get("Content-Type")).
        Assert:Equals("hello", oResp:AsText()).
    end method.

    @Test.
    method public void ReassemblesResponseSplitAcrossReads():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 200 OK" + chr(13)).
        oFake:Enqueue(chr(10) + "Content-Len").
        oFake:Enqueue("gth: 10" + cCrLf + cCrLf + "01234").
        oFake:Enqueue("56789").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("0123456789", oResp:AsText()).
    end method.

    @Test.
    method public void ClosesTransportAfterSuccess():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 204 No Content" + cCrLf + cCrLf).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsFalse(oFake:IsOpen).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void ReadsUntilCloseWhenNoContentLength():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.0 200 OK" + cCrLf + cCrLf + "abc").
        oFake:Enqueue("def").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("abcdef", oResp:AsText()).
    end method.

    @Test.
    method public void HeadRequestDoesNotWaitForBody():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 99999" + cCrLf + cCrLf).
        oResp = new Client(oFake):Execute(RequestBuilder:Head("http://example.com/"):Build()).
        Assert:Equals(200, oResp:StatusCode).
        Assert:Equals(0, integer(oResp:Body:Size)).
    end method.

    @Test.
    method public void ErrorStatusIsAResponseNotAnException():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 500 Internal Server Error" + cCrLf + "Content-Length: 4" + cCrLf + cCrLf + "boom").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals(500, oResp:StatusCode).
        Assert:IsFalse(oResp:IsSuccess).
        Assert:Equals("boom", oResp:AsText()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void TruncatedBodyRaisesProtocolError():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 50" + cCrLf + cCrLf + "only a bit").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void TransportIsClosedEvenWhenTheResponseIsBroken():
        var FakeTransport oFake = new FakeTransport().
        oFake:Enqueue("garbage" + cCrLf + cCrLf).
        do on error undo, leave:
            new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                /* expected */
            end catch.
        end.
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void PostBodyReachesTheWire():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 201 Created" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oResp = new Client(oFake):Execute(RequestBuilder:Post("http://example.com/items")
                                      :Body('~{"a":1~}', "application/json"):Build()).
        Assert:IsTrue(oFake:Sent:AsCharacter() matches "*" + cCrLf + cCrLf + '~{"a":1~}').
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Content-Length: 7") > 0).
    end method.

    @Test.
    method public void DecodesChunkedResponseSplitAcrossReads():
        var FakeTransport oFake = new FakeTransport().
        var Response oResp.
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + "5" + cCrLf + "he").
        oFake:Enqueue("llo" + cCrLf + "6" + cCrLf + " wor").
        oFake:Enqueue("ld" + cCrLf + "0" + cCrLf + cCrLf).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("hello world", oResp:AsText()).
    end method.

end class.
