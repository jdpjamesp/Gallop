/* Client:Trace - optional debug tracing. Off by default; secrets redacted; bodies opt-in. */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.
using Gallop.Http.Support.MemoryTraceWriter.

block-level on error undo, throw.

class Gallop.Http.ClientTraceTest:

    var private character cCrLf.
    var private FakeNetwork oNet.
    var private Client oClient.
    var private MemoryTraceWriter oTrace.
    var private character cGz = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000".   /* gzip of "hello hello hello hello hello" */

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
        oTrace  = new MemoryTraceWriter().
        oClient:Trace = oTrace.
    end method.

    method private character Ok(pcBody as character):
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Type: text/plain" + cCrLf + "Content-Length: " + string(length(pcBody)) + cCrLf + cCrLf + pcBody.
    end method.

    method private Response Get(pcUrl as character):
        return oClient:Execute(RequestBuilder:Get(pcUrl):Build()).
    end method.

    @Test.
    method public void NothingIsTracedWhenNoWriterIsSet():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:Trace = ?.
        Assert:Equals("x", Get("http://example.com/"):AsText()).
        Assert:Equals(0, oTrace:Count).
    end method.

    @Test.
    method public void RequestLineAndHeadersAreTraced():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:Execute(RequestBuilder:Get("http://example.com/a?x=1"):Header("X-Custom", "v1"):Build()).
        Assert:IsTrue(oTrace:Has("> GET http://example.com/a?x=1")).
        Assert:IsTrue(oTrace:Has("> X-Custom: v1")).
    end method.

    @Test.
    method public void SecretQueryParametersAreMaskedInTheTrace():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:Execute(RequestBuilder:Get("http://example.com/a?page=2&api_key=SECRET123&Token=T0K3N"):Build()).
        Assert:IsTrue(oTrace:Has("page=2")).
        Assert:IsFalse(oTrace:Has("SECRET123")).
        Assert:IsFalse(oTrace:Has("T0K3N")).
        Assert:IsTrue(oTrace:Has("api_key=<redacted>")).
    end method.

    @Test.
    method public void SecretsAreRedactedInRequestAndResponseHeaders():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Set-Cookie: session=topsecret" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oClient:Execute(RequestBuilder:Get("http://example.com/")
                            :Header("Authorization", "Bearer s3cr3t")
                            :Header("Cookie", "a=hunter2")
                            :Header("DB-Api-Key", "k3y")
                            :Header("Proxy-Authorization", "Basic abc"):Build()).
        Assert:IsTrue(oTrace:Has("> Authorization: <redacted>")).
        Assert:IsTrue(oTrace:Has("> Cookie: <redacted>")).
        Assert:IsTrue(oTrace:Has("< Set-Cookie: <redacted>")).
        Assert:IsFalse(oTrace:Has("s3cr3t")).
        Assert:IsFalse(oTrace:Has("hunter2")).
        Assert:IsFalse(oTrace:Has("topsecret")).
        Assert:IsFalse(oTrace:Has("k3y")).
        Assert:IsFalse(oTrace:Has("Basic abc")).
    end method.

    @Test.
    method public void ExtraHeadersCanBeAddedToTheRedactionList():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:RedactedHeaders = oClient:RedactedHeaders + ",X-Internal-Token".
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("X-Internal-Token", "abc123"):Build()).
        Assert:IsFalse(oTrace:Has("abc123")).
        Assert:IsTrue(oTrace:Has("> X-Internal-Token: <redacted>")).
    end method.

    @Test.
    method public void ResponseStatusAndHeadersAreTraced():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("hello")).
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("< 200 OK")).
        Assert:IsTrue(oTrace:Has("< Content-Type: text/plain")).
    end method.

    @Test.
    method public void ConnectionReuseIsTraced():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("1")).
        oFake:Enqueue(Ok("2")).
        Get("http://example.com/a").
        Assert:IsTrue(oTrace:Has("new connection to example.com:80")).
        Get("http://example.com/b").
        Assert:IsTrue(oTrace:Has("reused connection to example.com:80")).
    end method.

    @Test.
    method public void SummaryHasTimingAndByteCounts():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("hello")).
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("* done GET http://example.com/ -> 200")).
        Assert:IsTrue(oTrace:Has("received 5 bytes")).
        Assert:IsTrue(oTrace:Has(" ms")).
    end method.

    @Test.
    method public void RedirectHopsAreTraced():
        var FakeTransport oF1.
        oF1 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: /next" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oF1:Enqueue(Ok("y")).
        Get("http://example.com/start").
        Assert:IsTrue(oTrace:Has("* redirect 1: 302 -> http://example.com/next")).
    end method.

    @Test.
    method public void DecodingIsTraced():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: gzip" + cCrLf + "Content-Length: 29" + cCrLf + cCrLf).
        oFake:EnqueueHex("1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000").
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("* decoded gzip")).
    end method.

    @Test.
    method public void BodiesAreNotTracedByDefault():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("response-body-text")).
        oClient:Execute(RequestBuilder:Post("http://example.com/"):Body("request-body-text", "text/plain"):Build()).
        Assert:IsFalse(oTrace:Has("request-body-text")).
        Assert:IsFalse(oTrace:Has("response-body-text")).
    end method.

    @Test.
    method public void BodiesCanBeTracedAndAreCapped():
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("response-body-text")).
        oClient:TraceBodies = true.
        oClient:TraceBodyLimit = 8.
        oClient:Execute(RequestBuilder:Post("http://example.com/"):Body("request-body-text", "text/plain"):Build()).
        Assert:IsTrue(oTrace:Has("> body (17 bytes): request-")).
        Assert:IsFalse(oTrace:Has("request-body-text")).
        Assert:IsTrue(oTrace:Has("< body (18 bytes): response")).
        Assert:IsFalse(oTrace:Has("response-body-text")).
    end method.

    /* A text response whose body is given as hex; pcExtra is extra header lines, each ending in CRLF. */
    method private void EnqueueHexText(pcType as character, pcExtra as character, pcHex as character):
        var FakeTransport oFake.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Type: " + pcType + cCrLf + pcExtra
                      + "Content-Length: " + string(length(pcHex) / 2) + cCrLf + cCrLf).
        oFake:EnqueueHex(pcHex).
        oClient:TraceBodies = true.
    end method.

    @Test.
    method public void CompressedBodyIsTracedDecoded():
        EnqueueHexText("text/plain", "Content-Encoding: gzip" + cCrLf, cGz).
        Assert:Equals("hello hello hello hello hello", Get("http://example.com/"):AsText()).
        Assert:IsTrue(oTrace:Has("< Content-Encoding: gzip")).
        Assert:IsTrue(oTrace:Has("< body (29 bytes): hello hello hello hello hello")).
    end method.

    @Test.
    method public void BodyLeftEncodedIsNotTracedAndDoesNotFail():
        var Response oResp.
        EnqueueHexText("text/plain", "Content-Encoding: gzip" + cCrLf, cGz).
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("Accept-Encoding", "gzip"):Build()).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:IsTrue(oTrace:Has(substitute("< body (&1 bytes): <gzip encoded, skipped>", length(cGz) / 2))).
    end method.

    @Test.
    method public void BodyThatIsNotUtf8DoesNotFailTheRequest():
        EnqueueHexText("text/plain; charset=iso-8859-1", "", "636166E92E").     /* "caf<e-acute>." in Latin-1 */
        Assert:Equals(200, Get("http://example.com/"):StatusCode).
        Assert:IsTrue(oTrace:Has("< body (5 bytes): <not valid UTF-8, skipped>")).
    end method.

    @Test.
    method public void BodyCutInsideAMultibyteCharacterDoesNotFail():
        EnqueueHexText("text/plain", "", "616263E282AC646566").                  /* "abc<euro>def" */
        oClient:TraceBodyLimit = 5.
        Assert:Equals(200, Get("http://example.com/"):StatusCode).
        Assert:IsTrue(oTrace:Has("< body (9 bytes): abc")).
    end method.

    @Test.
    method public void FailuresAreTracedAndStillRaised():
        var FakeTransport oFake.
        var logical lThrown.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 50" + cCrLf + cCrLf + "short").
        do on error undo, leave:
            Get("http://example.com/").
            catch e as Gallop.Http.Errors.ProtocolError:
                lThrown = true.
            end catch.
        end.
        Assert:IsTrue(lThrown).
        Assert:IsTrue(oTrace:Has("! ProtocolError")).
    end method.

end class.
