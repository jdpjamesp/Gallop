/* Bodies, auth and header fidelity over a real socket (server: tests/server/server.py). */
using OpenEdge.Core.Assert.
using Gallop.Http.Body.FormData.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.BodyIntegrationTest:

    define private variable cBase as character no-undo.
    define private variable cDir  as character no-undo.

    constructor public BodyIntegrationTest():
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
        cDir = session:temp-directory.
    end constructor.

    method private JsonObject Exchange(poBuilder as RequestBuilder):
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        oClient = new Client().
        oResp = oClient:Execute(poBuilder:Build()).
        Assert:Equals(200, oResp:StatusCode).
        return cast(oResp:AsJson(), JsonObject).
    end method.

    method private character BigFile(pcName as character, piKb as integer):
        define variable cPath as character no-undo.
        define variable cLine as character no-undo.
        define variable i     as integer   no-undo.
        cPath = cDir + pcName.
        cLine = fill("abcdefghij", 100).                 /* 1000 bytes */
        output to value(cPath).
        do i = 1 to piKb:
            put unformatted cLine.
        end.
        output close.
        return cPath.
    end method.

    method private character Sha(pcPath as character):
        define variable mAll as memptr no-undo.
        do on error undo, throw:
            copy-lob from file pcPath to mAll.
            return lower(string(hex-encode(message-digest("SHA-256", mAll)))).
            finally:
                set-size(mAll) = 0.
            end finally.
        end.
    end method.

    @Test.
    method public void LargeFileUploadStreamsIntact():
        define variable cPath as character  no-undo.
        define variable oJson as JsonObject no-undo.
        cPath = BigFile("gallop-up1.bin", 3000).
        oJson = Exchange(RequestBuilder:Put(cBase + "/digest"):File(cPath, "application/octet-stream")).
        Assert:Equals(3000000, oJson:GetInt64("length")).
        Assert:Equals(Sha(cPath), oJson:GetCharacter("sha256")).
        Assert:Equals("application/octet-stream", oJson:GetCharacter("contentType")).
        os-delete value(cPath).
    end method.

    @Test.
    method public void MultipartUploadSendsExactlyTheAnnouncedBytes():
        define variable cPath as character     no-undo.
        define variable oMp   as MultipartBody no-undo.
        define variable oJson as JsonObject    no-undo.
        cPath = BigFile("gallop-up2.bin", 700).
        oMp = new MultipartBody().
        oMp:AddField("title", "caf" + chr(233)).
        oMp:AddFile("data", cPath, "application/octet-stream").
        oJson = Exchange(RequestBuilder:Post(cBase + "/digest"):Multipart(oMp)).
        Assert:Equals(oMp:ContentLength, oJson:GetInt64("length")).
        Assert:Equals(string(oMp:ContentLength), oJson:GetCharacter("contentLength")).
        Assert:Equals(oMp:ContentType, oJson:GetCharacter("contentType")).
        os-delete value(cPath).
    end method.

    @Test.
    method public void JsonPostArrivesAsJson():
        define variable oBody as JsonObject no-undo.
        define variable oJson as JsonObject no-undo.
        oBody = new JsonObject().
        oBody:Add("k", "v").
        oJson = Exchange(RequestBuilder:Post(cBase + "/echo"):Json(oBody)).
        Assert:Equals('~{"k":"v"~}', oJson:GetCharacter("body")).
        Assert:Equals("application/json", oJson:GetJsonObject("headers"):GetCharacter("Content-Type")).
    end method.

    @Test.
    method public void FormPostArrivesUrlEncoded():
        define variable oForm as FormData   no-undo.
        define variable oJson as JsonObject no-undo.
        oForm = new FormData().
        oForm:Add("a", "x y").
        oForm:Add("b", "1&2").
        oJson = Exchange(RequestBuilder:Post(cBase + "/echo"):Form(oForm)).
        Assert:Equals("a=x%20y&b=1%262", oJson:GetCharacter("body")).
    end method.

    @Test.
    method public void BasicAndBearerAuthHeadersArrive():
        define variable oJson as JsonObject no-undo.
        oJson = Exchange(RequestBuilder:Get(cBase + "/echo"):Basic("Aladdin", "open sesame")).
        Assert:Equals("Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==", oJson:GetJsonObject("headers"):GetCharacter("Authorization")).
        oJson = Exchange(RequestBuilder:Get(cBase + "/echo"):Bearer("tok.en")).
        Assert:Equals("Bearer tok.en", oJson:GetJsonObject("headers"):GetCharacter("Authorization")).
    end method.

    @Test.
    method public void QueryParametersArriveEncoded():
        define variable oJson as JsonObject no-undo.
        oJson = Exchange(RequestBuilder:Get(cBase + "/echo"):Query("q", "a b&c"):Query("n", "1")).
        Assert:Equals("/echo?q=a%20b%26c&n=1", oJson:GetCharacter("path")).
    end method.

    /* ---- headers are never dropped ---- */

    @Test.
    method public void EveryRequestHeaderTheCallerSetsArrives():
        define variable oJson as JsonObject no-undo.
        define variable oHdr  as JsonObject no-undo.
        oJson = Exchange(RequestBuilder:Get(cBase + "/echo")
                       :Header("X-One", "1"):Header("x-lower", "2"):Header("X-Trace-Id", "abc-123")
                       :Header("Accept", "application/json"):Header("Accept-Language", "en-GB")
                       :Header("If-None-Match", '"etag"'):Header("Cache-Control", "no-cache")
                       :Header("User-Agent", "MyApp/9"):Header("X-Empty", "")).
        oHdr = oJson:GetJsonObject("headers").
        Assert:Equals("1", oHdr:GetCharacter("X-One")).
        Assert:Equals("2", oHdr:GetCharacter("x-lower")).
        Assert:Equals("abc-123", oHdr:GetCharacter("X-Trace-Id")).
        Assert:Equals("application/json", oHdr:GetCharacter("Accept")).
        Assert:Equals("en-GB", oHdr:GetCharacter("Accept-Language")).
        Assert:Equals('"etag"', oHdr:GetCharacter("If-None-Match")).
        Assert:Equals("no-cache", oHdr:GetCharacter("Cache-Control")).
        Assert:Equals("MyApp/9", oHdr:GetCharacter("User-Agent")).
        Assert:IsTrue(oHdr:Has("X-Empty")).
    end method.

    @Test.
    method public void RepeatedAndOddResponseHeadersAllReachTheCaller():
        define variable oResp   as Response no-undo.
        define variable i       as integer  no-undo.
        define variable iCookie as integer  no-undo.
        define variable iMulti  as integer  no-undo.
        oResp = new Client():Execute(RequestBuilder:Get(cBase + "/dup-headers"):Build()).
        do i = 1 to oResp:Headers:Count:
            if oResp:Headers:NameAt(i) = "Set-Cookie" then iCookie = iCookie + 1.
            if oResp:Headers:NameAt(i) = "X-Multi" then iMulti = iMulti + 1.
        end.
        Assert:Equals(2, iCookie).
        Assert:Equals(2, iMulti).
        Assert:Equals("one, two", oResp:Headers:Get("X-Multi")).
        Assert:Equals("yes", oResp:Headers:Get("X-LOWER-CASE")).         /* lookups are case-insensitive */
        Assert:IsTrue(oResp:Headers:Has("X-Empty")).
    end method.

end class.
