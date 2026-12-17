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

    define private variable cCrLf   as character         no-undo.
    define private variable oNet    as FakeNetwork       no-undo.
    define private variable oClient as Client            no-undo.
    define private variable oTrace  as MemoryTraceWriter no-undo.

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
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:Trace = ?.
        Assert:Equals("x", Get("http://example.com/"):AsText()).
        Assert:Equals(0, oTrace:Count).
    end method.

    @Test.
    method public void RequestLineAndHeadersAreTraced():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:Execute(RequestBuilder:Get("http://example.com/a?x=1"):Header("X-Custom", "v1"):Build()).
        Assert:IsTrue(oTrace:Has("> GET http://example.com/a?x=1")).
        Assert:IsTrue(oTrace:Has("> X-Custom: v1")).
    end method.

    @Test.
    method public void SecretQueryParametersAreMaskedInTheTrace():
        define variable oFake as FakeTransport no-undo.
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
        define variable oFake as FakeTransport no-undo.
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
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("x")).
        oClient:RedactedHeaders = oClient:RedactedHeaders + ",X-Internal-Token".
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Header("X-Internal-Token", "abc123"):Build()).
        Assert:IsFalse(oTrace:Has("abc123")).
        Assert:IsTrue(oTrace:Has("> X-Internal-Token: <redacted>")).
    end method.

    @Test.
    method public void ResponseStatusAndHeadersAreTraced():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("hello")).
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("< 200 OK")).
        Assert:IsTrue(oTrace:Has("< Content-Type: text/plain")).
    end method.

    @Test.
    method public void ConnectionReuseIsTraced():
        define variable oFake as FakeTransport no-undo.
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
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("hello")).
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("* done GET http://example.com/ -> 200")).
        Assert:IsTrue(oTrace:Has("received 5 bytes")).
        Assert:IsTrue(oTrace:Has(" ms")).
    end method.

    @Test.
    method public void RedirectHopsAreTraced():
        define variable oF1 as FakeTransport no-undo.
        define variable oF2 as FakeTransport no-undo.
        oF1 = oNet:Add().
        oF1:Enqueue("HTTP/1.1 302 Found" + cCrLf + "Location: /next" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        oF1:Enqueue(Ok("y")).
        Get("http://example.com/start").
        Assert:IsTrue(oTrace:Has("* redirect 1: 302 -> http://example.com/next")).
    end method.

    @Test.
    method public void DecodingIsTraced():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: gzip" + cCrLf + "Content-Length: 29" + cCrLf + cCrLf).
        oFake:EnqueueHex("1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000").
        Get("http://example.com/").
        Assert:IsTrue(oTrace:Has("* decoded gzip")).
    end method.

    @Test.
    method public void BodiesAreNotTracedByDefault():
        define variable oFake as FakeTransport no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok("response-body-text")).
        oClient:Execute(RequestBuilder:Post("http://example.com/"):Body("request-body-text", "text/plain"):Build()).
        Assert:IsFalse(oTrace:Has("request-body-text")).
        Assert:IsFalse(oTrace:Has("response-body-text")).
    end method.

    @Test.
    method public void BodiesCanBeTracedAndAreCapped():
        define variable oFake as FakeTransport no-undo.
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

    @Test.
    method public void FailuresAreTracedAndStillRaised():
        define variable oFake   as FakeTransport no-undo.
        define variable lThrown as logical       no-undo.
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
