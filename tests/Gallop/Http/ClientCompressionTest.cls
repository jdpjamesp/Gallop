/* Content-Encoding handling in Client: request header, decoding, header views, opt-outs and failures. */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientCompressionTest:

    define private variable cCrLf as character no-undo.
    define private variable cGz    as character no-undo.   /* gzip of "hello hello hello hello hello" */
    define private variable cGzBad as character no-undo.   /* same with a wrong CRC */

    constructor public ClientCompressionTest():
        cCrLf = chr(13) + chr(10).
        cGz    = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000".
        cGzBad = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F7D253381D000000".
    end constructor.

    /* A canned response whose body is the given hex bytes. */
    method private FakeTransport Reply(pcHeaders as character, pcBodyHex as character):
        define variable oFake as FakeTransport no-undo.
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + pcHeaders + "Content-Length: " + string(length(pcBodyHex) / 2) + cCrLf + cCrLf).
        oFake:EnqueueHex(pcBodyHex).
        return oFake.
    end method.

    @Test.
    method public void AcceptEncodingIsSentByDefault():
        define variable oFake as FakeTransport no-undo.
        oFake = Reply("", cGz).
        new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Accept-Encoding: gzip, deflate" + cCrLf) > 0).
    end method.

    @Test.
    method public void GzipBodyIsDecodedAndHeadersAreTheDecodedView():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf + "X-Custom: kept" + cCrLf, cGz).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("hello hello hello hello hello", oResp:AsText()).
        Assert:IsTrue(oResp:WasDecoded).
        Assert:IsFalse(oResp:Headers:Has("Content-Encoding")).
        Assert:IsFalse(oResp:Headers:Has("Content-Length")).
        Assert:Equals("kept", oResp:Headers:Get("X-Custom")).
    end method.

    @Test.
    method public void RawHeadersKeepEverythingTheServerSent():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf + "X-Custom: kept" + cCrLf, cGz).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:Equals("gzip", oResp:RawHeaders:Get("content-encoding")).
        Assert:Equals(string(length(cGz) / 2), oResp:RawHeaders:Get("Content-Length")).
        Assert:Equals("kept", oResp:RawHeaders:Get("X-Custom")).
    end method.

    @Test.
    method public void UncompressedResponsesAreUntouched():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:Equals("5", oResp:Headers:Get("Content-Length")).
        Assert:Equals("hello", oResp:AsText()).
    end method.

    @Test.
    method public void IdentityCodingIsAccepted():
        define variable oFake as FakeTransport no-undo.
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: identity" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello").
        Assert:Equals("hello", new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()):AsText()).
    end method.

    @Test.
    method public void DecompressCanBeSwitchedOff():
        define variable oFake   as FakeTransport no-undo.
        define variable oClient as Client        no-undo.
        define variable oResp   as Response      no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf, cGz).
        oClient = new Client(oFake).
        oClient:Decompress = false.
        oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Accept-Encoding: identity" + cCrLf) > 0).   /* the plain default */
        Assert:IsFalse(oResp:WasDecoded).
        Assert:Equals("gzip", oResp:Headers:Get("Content-Encoding")).
        Assert:Equals(length(cGz) / 2, integer(oResp:Body:Size)).
    end method.

    @Test.
    method public void ACallerSetAcceptEncodingIsRespectedAndTheBodyLeftAlone():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf, cGz).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Header("Accept-Encoding", "gzip;q=0.5"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Accept-Encoding: gzip;q=0.5" + cCrLf) > 0).
        Assert:IsFalse(index(oFake:Sent:AsCharacter(), "gzip, deflate") > 0).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:Equals("gzip", oResp:Headers:Get("Content-Encoding")).
    end method.

    @Test.
    method public void AnUnknownCodingIsLeftUndecoded():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: br" + cCrLf + "Content-Length: 4" + cCrLf + cCrLf + "abcd").
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:Equals("br", oResp:Headers:Get("Content-Encoding")).
        Assert:Equals("abcd", oResp:AsText()).
    end method.

    @Test.
    method public void HeadResponsesWithAContentEncodingAreFine():
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response      no-undo.
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: gzip" + cCrLf + "Content-Length: 29" + cCrLf + cCrLf).
        oResp = new Client(oFake):Execute(RequestBuilder:Head("http://example.com/"):Build()).
        Assert:Equals(0, integer(oResp:Body:Size)).
        Assert:Equals("gzip", oResp:Headers:Get("Content-Encoding")).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void ACorruptBodyRaisesDecompressionError():
        new Client(Reply("Content-Encoding: gzip" + cCrLf, cGzBad)):Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void ChecksumVerificationCanBeSwitchedOffOnTheClient():
        define variable oFake   as FakeTransport no-undo.
        define variable oClient as Client        no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf, cGzBad).
        oClient = new Client(oFake).
        oClient:VerifyChecksum = false.
        Assert:Equals("hello hello hello hello hello",
                      oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()):AsText()).
    end method.

    @Test(expected="Gallop.Http.Errors.DecodedSizeLimitError").
    method public void MaxDecodedSizeStopsBombs():
        define variable oClient as Client no-undo.
        oClient = new Client(Reply("Content-Encoding: gzip" + cCrLf, cGz)).
        oClient:MaxDecodedSize = 10.
        oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    end method.

    @Test.
    method public void ADecodingFailureStillClosesTheTransport():
        define variable oFake as FakeTransport no-undo.
        oFake = Reply("Content-Encoding: gzip" + cCrLf + "Connection: close" + cCrLf, cGzBad).
        do on error undo, leave:
            new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                /* expected */
            end catch.
        end.
        Assert:Equals(1, oFake:CloseCount).
    end method.

end class.
