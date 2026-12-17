using OpenEdge.Core.Assert.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Request.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.Wire.RequestWriterTest:

    define private variable cCrLf as character no-undo.

    constructor public RequestWriterTest():
        cCrLf = chr(13) + chr(10).
    end constructor.

    method private character Wire(poRequest as Request):
        return RequestWriter:Write(poRequest):AsCharacter().
    end method.

    @Test.
    method public void WritesSimpleGet():
        define variable cWire as character no-undo.
        cWire = Wire(RequestBuilder:Get("http://example.com/path?q=1"):Build()).
        Assert:IsTrue(cWire begins "GET /path?q=1 HTTP/1.1" + cCrLf).
        Assert:IsTrue(index(cWire, cCrLf + "Host: example.com" + cCrLf) > 0).
        Assert:IsTrue(index(cWire, cCrLf + "Connection: close" + cCrLf) > 0).
        Assert:IsTrue(index(cWire, cCrLf + "User-Agent: Gallop/") > 0).
        Assert:IsTrue(cWire matches "*" + cCrLf + cCrLf).
        Assert:IsFalse(index(cWire, "Content-Length") > 0).
    end method.

    @Test.
    method public void HostHeaderIncludesNonDefaultPort():
        Assert:IsTrue(index(Wire(RequestBuilder:Get("http://localhost:8080/"):Build()),
                            cCrLf + "Host: localhost:8080" + cCrLf) > 0).
    end method.

    @Test.
    method public void WritesPostBodyWithContentLengthAndType():
        define variable cWire as character no-undo.
        cWire = Wire(RequestBuilder:Post("http://example.com/api")
                         :Body("héllo", "text/plain; charset=utf-8"):Build()).
        Assert:IsTrue(cWire begins "POST /api HTTP/1.1" + cCrLf).
        /* é is two bytes in UTF-8, so the body is 6 bytes */
        Assert:IsTrue(index(cWire, cCrLf + "Content-Length: 6" + cCrLf) > 0).
        Assert:IsTrue(index(cWire, cCrLf + "Content-Type: text/plain; charset=utf-8" + cCrLf) > 0).
        Assert:IsTrue(cWire matches "*" + cCrLf + cCrLf + "héllo").
    end method.

    @Test.
    method public void PostWithoutBodySendsZeroContentLength():
        Assert:IsTrue(index(Wire(RequestBuilder:Post("http://example.com/"):Build()),
                            cCrLf + "Content-Length: 0" + cCrLf) > 0).
    end method.

    @Test.
    method public void UserHeadersOverrideDefaults():
        define variable cWire as character no-undo.
        cWire = Wire(RequestBuilder:Get("http://example.com/")
                         :Header("User-Agent", "mine/1")
                         :Header("X-Trace", "abc")
                         :Header("Connection", "keep-alive"):Build()).
        Assert:IsTrue(index(cWire, cCrLf + "User-Agent: mine/1" + cCrLf) > 0).
        Assert:IsFalse(index(cWire, "Gallop/") > 0).
        Assert:IsTrue(index(cWire, cCrLf + "X-Trace: abc" + cCrLf) > 0).
        Assert:IsTrue(index(cWire, cCrLf + "Connection: keep-alive" + cCrLf) > 0).
        Assert:IsFalse(index(cWire, "Connection: close") > 0).
    end method.

    @Test.
    method public void WritesOtherVerbs():
        Assert:IsTrue(Wire(RequestBuilder:Put("http://h/x"):Build()) begins "PUT /x HTTP/1.1").
        Assert:IsTrue(Wire(RequestBuilder:Patch("http://h/x"):Build()) begins "PATCH /x HTTP/1.1").
        Assert:IsTrue(Wire(RequestBuilder:Delete("http://h/x"):Build()) begins "DELETE /x HTTP/1.1").
        Assert:IsTrue(Wire(RequestBuilder:Head("http://h/x"):Build()) begins "HEAD /x HTTP/1.1").
        Assert:IsTrue(Wire(RequestBuilder:Options("http://h/x"):Build()) begins "OPTIONS /x HTTP/1.1").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void MethodWithASpaceOrLineBreakIsRefused():
        RequestWriter:Write(new Request("GET / HTTP/1.1" + chr(13) + chr(10) + "X: y", Url:Parse("http://example.com/"))).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void RejectsHeaderValueWithLineBreak():
        Wire(RequestBuilder:Get("http://example.com/")
                 :Header("X-Bad", "a" + cCrLf + "Injected: yes"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void RejectsHeaderNameWithColon():
        Wire(RequestBuilder:Get("http://example.com/"):Header("Bad:Name", "v"):Build()).
    end method.

    @Test.
    method public void KeepAliveWriteOmitsTheConnectionHeader():
        define variable cWire as character no-undo.
        cWire = RequestWriter:Write(RequestBuilder:Get("http://example.com/"):Build(), true):AsCharacter().
        Assert:IsFalse(index(cWire, "Connection:") > 0).
    end method.

    @Test.
    method public void StreamedBodyHeadAnnouncesTheStreamLengthAndCarriesNoBody():
        define variable oMp   as MultipartBody no-undo.
        define variable oReq  as Request       no-undo.
        define variable cHead as character     no-undo.
        oMp = new MultipartBody().
        oMp:AddField("a", "1").
        oReq = RequestBuilder:Post("http://h/up"):Multipart(oMp):Build().
        cHead = RequestWriter:WriteHead(oReq, true):AsCharacter().
        Assert:IsTrue(index(cHead, "Content-Length: " + string(oMp:ContentLength) + cCrLf) > 0).
        Assert:IsTrue(cHead matches "*" + cCrLf + cCrLf).
        Assert:IsFalse(index(cHead, "Content-Disposition") > 0).
    end method.

    @Test.
    method public void CallerHeadersAreSentVerbatimInOrderWithCasePreserved():
        define variable cW as character no-undo.
        cW = Wire(RequestBuilder:Get("http://h/"):Header("x-lower", "1"):Header("X-Mixed-CASE", "2"):Header("Accept", "text/plain"):Build()).
        Assert:IsTrue(index(cW, cCrLf + "x-lower: 1" + cCrLf + "X-Mixed-CASE: 2" + cCrLf + "Accept: text/plain" + cCrLf) > 0).
        Assert:IsFalse(index(cW, "Accept: */*") > 0).      /* the caller's Accept replaces the default */
    end method.

end class.
