/* Streamed bodies (multipart, files) through Client, using the in-memory transport. */
using OpenEdge.Core.Assert.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.

block-level on error undo, throw.

class Gallop.Http.ClientBodyTest:

    define private variable cCrLf   as character   no-undo.
    define private variable oNet    as FakeNetwork no-undo.
    define private variable oClient as Client      no-undo.

    @Setup.
    method public void Setup():
        cCrLf   = chr(13) + chr(10).
        oNet    = new FakeNetwork().
        oClient = new Client(oNet).
        oClient:ReadBufferSize = 16.        /* tiny chunks: exercises the chunk loop */
    end method.

    method private character Ok():
        return "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf + "ok".
    end method.

    method private MultipartBody UploadForm():
        define variable oMp as MultipartBody no-undo.
        oMp = new MultipartBody().
        oMp:AddField("alpha", "0123456789012345678901234567890123456789").
        return oMp.
    end method.

    @Test.
    method public void StreamedBodyIsSentWholeAfterTheHead():
        define variable oFake as FakeTransport no-undo.
        define variable oMp   as MultipartBody no-undo.
        define variable cSent as character     no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok()).
        oMp = UploadForm().
        oClient:Execute(RequestBuilder:Post("http://h/up"):Multipart(oMp):Build()).
        cSent = oFake:Sent:AsCharacter().
        Assert:IsTrue(index(cSent, "Content-Length: " + string(oMp:ContentLength) + cCrLf) > 0, "len").
        Assert:IsTrue(index(cSent, cCrLf + cCrLf + "--" + oMp:Boundary + cCrLf) > 0, "start").
        Assert:Equals("--" + oMp:Boundary + "--" + cCrLf, substring(cSent, length(cSent) - length(oMp:Boundary) - 5)).
        Assert:IsTrue(index(cSent, "0123456789012345678901234567890123456789") > 0).
    end method.

    @Test.
    method public void Redirect307ReplaysTheStreamedBody():
        define variable oA  as FakeTransport no-undo.
        define variable oB  as FakeTransport no-undo.
        define variable oMp as MultipartBody no-undo.
        oA = oNet:Add().
        oB = oNet:Add().
        oA:Enqueue("HTTP/1.1 307 Temporary Redirect" + cCrLf + "Location: /two" + cCrLf + "Content-Length: 0" + cCrLf + "Connection: close" + cCrLf + cCrLf).
        oB:Enqueue(Ok()).
        oMp = UploadForm().
        oClient:Execute(RequestBuilder:Post("http://h/one"):Multipart(oMp):Build()).
        Assert:IsTrue(index(oA:Sent:AsCharacter(), "0123456789012345678901234567890123456789") > 0).
        Assert:IsTrue(index(oB:Sent:AsCharacter(), "0123456789012345678901234567890123456789") > 0).
        Assert:IsTrue(oB:Sent:AsCharacter() begins "POST /two").
    end method.

    @Test.
    method public void Redirect303DropsTheStreamedBodyAndItsLength():
        define variable oA  as FakeTransport no-undo.
        define variable oB  as FakeTransport no-undo.
        define variable cB  as character     no-undo.
        oA = oNet:Add().
        oB = oNet:Add().
        oA:Enqueue("HTTP/1.1 303 See Other" + cCrLf + "Location: /done" + cCrLf + "Content-Length: 0" + cCrLf + "Connection: close" + cCrLf + cCrLf).
        oB:Enqueue(Ok()).
        oClient:Execute(RequestBuilder:Post("http://h/up"):Multipart(UploadForm()):Build()).
        cB = oB:Sent:AsCharacter().
        Assert:IsTrue(cB begins "GET /done").
        Assert:IsFalse(index(cB, "alpha") > 0).
        Assert:IsFalse(index(cB, "multipart/form-data") > 0).
    end method.

    @Test.
    method public void ZeroLengthFileSendsContentLengthZeroForPut():
        define variable oFake as FakeTransport no-undo.
        define variable cPath as character     no-undo.
        oFake = oNet:Add().
        oFake:Enqueue(Ok()).
        cPath = session:temp-directory + "gallop-empty.bin".
        output to value(cPath).
        output close.
        oClient:Execute(RequestBuilder:Put("http://h/f"):File(cPath, "application/octet-stream"):Build()).
        Assert:IsTrue(index(oFake:Sent:AsCharacter(), "Content-Length: 0") > 0).
        os-delete value(cPath).
    end method.

end class.
