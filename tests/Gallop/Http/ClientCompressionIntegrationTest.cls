/* Real sockets against tests/server/server.py: gzip/deflate responses of several sizes (the larger ones cross
   the inflater's 256 KB output flushes and 32 KB window slides), corruption, and negotiation. */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.Bytes.

block-level on error undo, throw.

class Gallop.Http.ClientCompressionIntegrationTest:

    define private variable cBase as character no-undo.

    constructor public ClientCompressionIntegrationTest():
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
    end constructor.

    /* GET the path and check the decoded body matches the length and MD5 the server reports for the original. */
    method private Response GetAndVerify(pcPath as character):
        define variable oResp as Response no-undo.
        oResp = new Client():Execute(RequestBuilder:Get(cBase + pcPath):Build()).
        Assert:Equals(200, oResp:StatusCode).
        Assert:Equals(int64(oResp:Headers:Get("X-Plain-Length")), oResp:Body:Size).
        Assert:Equals(oResp:Headers:Get("X-Plain-Md5"), Bytes:Md5Hex(oResp:Body)).
        return oResp.
    end method.

    @Test.
    method public void SmallGzipBodyIsDecoded():
        define variable oResp as Response no-undo.
        oResp = GetAndVerify("/gzip/200").
        Assert:IsTrue(oResp:WasDecoded).
        Assert:IsFalse(oResp:Headers:Has("Content-Encoding")).
        Assert:Equals("gzip", oResp:RawHeaders:Get("Content-Encoding")).
        Assert:Equals("kept", oResp:Headers:Get("X-Custom")).
    end method.

    @Test.
    method public void MediumGzipBodyIsDecoded():
        GetAndVerify("/gzip/50000").
    end method.

    @Test.
    method public void LargeGzipBodyCrossesTheOutputBufferAndWindow():
        GetAndVerify("/gzip/1000000").
    end method.

    @Test.
    method public void ZlibWrappedDeflateIsDecoded():
        GetAndVerify("/deflate/300000").
    end method.

    @Test.
    method public void RawDeflateIsDecoded():
        GetAndVerify("/rawdeflate/300000").
    end method.

    @Test.
    method public void MultiMemberGzipIsDecoded():
        GetAndVerify("/gzip-multi/100000").
    end method.

    @Test.
    method public void DoubleEncodedBodiesAreDecodedInReverseOrder():
        GetAndVerify("/gzip-twice/20000").
    end method.

    @Test.
    method public void ServerNegotiatesGzipBecauseWeAsked():
        define variable oResp as Response no-undo.
        oResp = GetAndVerify("/negotiate/20000").
        Assert:IsTrue(oResp:WasDecoded).
    end method.

    @Test.
    method public void WithDecompressOffTheServerSendsIdentity():
        define variable oResp   as Response no-undo.
        define variable oClient as Client   no-undo.
        oClient = new Client().
        oClient:Decompress = false.
        oResp = oClient:Execute(RequestBuilder:Get(cBase + "/negotiate/20000"):Build()).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:IsFalse(oResp:Headers:Has("Content-Encoding")).
        Assert:Equals(Bytes:Md5Hex(oResp:Body), oResp:Headers:Get("X-Plain-Md5")).
    end method.

    @Test.
    method public void AnUnsupportedCodingPassesThroughUntouched():
        define variable oResp as Response no-undo.
        oResp = new Client():Execute(RequestBuilder:Get(cBase + "/br/1000"):Build()).
        Assert:IsFalse(oResp:WasDecoded).
        Assert:Equals("br", oResp:Headers:Get("Content-Encoding")).
        Assert:Equals(1000, integer(oResp:Body:Size)).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void CorruptGzipRaisesDecompressionError():
        new Client():Execute(RequestBuilder:Get(cBase + "/gzip-corrupt/100000"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void TruncatedGzipRaisesDecompressionError():
        new Client():Execute(RequestBuilder:Get(cBase + "/gzip-trunc/100000"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.DecompressionError").
    method public void WrongCrcRaisesDecompressionError():
        new Client():Execute(RequestBuilder:Get(cBase + "/gzip-badcrc/10000"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.DecodedSizeLimitError").
    method public void TheDecodedSizeLimitAppliesToRealResponses():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:MaxDecodedSize = 1000.
        oClient:Execute(RequestBuilder:Get(cBase + "/gzip/50000"):Build()).
    end method.

    @Test.
    method public void TheConnectionIsReusableAfterADecodedResponse():
        define variable oClient as Client   no-undo.
        define variable oFirst  as Response no-undo.
        define variable oSecond as Response no-undo.
        oClient = new Client().
        oFirst  = oClient:Execute(RequestBuilder:Get(cBase + "/gzip/1000"):Build()).
        oSecond = oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()).
        Assert:Equals(200, oSecond:StatusCode).
        Assert:Equals(1, oClient:Pool:IdleCount).
    end method.

end class.
