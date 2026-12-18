using OpenEdge.Core.Assert.
using Gallop.Http.Body.FileBody.
using Gallop.Http.Body.FormData.
using Gallop.Http.Body.IBodySource.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Body.UrlEncoder.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.InvalidRequestError.

block-level on error undo, throw.

class Gallop.Http.Body.BodySourceTest:

    var private character cDir.

    @Setup.
    method public void Setup():
        cDir = session:temp-directory.
    end method.

    method private character Drain(poSrc as IBodySource, piChunk as int64):
        var ByteBuffer oAll = new ByteBuffer().
        var int64 iGot.
        var character cText.
        repeat:
            iGot = poSrc:ReadChunk(oAll, piChunk).
            if iGot = 0 then leave.
        end.
        cText = oAll:AsCharacter().
        Assert:Equals(poSrc:ContentLength, oAll:Size).
        return cText.
    end method.

    method private character MakeFile(pcName as character, pcText as character):
        var character cPath.
        cPath = cDir + pcName.
        output to value(cPath).
        put unformatted pcText.
        output close.
        return cPath.
    end method.

    /* ---- UrlEncoder / FormData ---- */

    @Test.
    method public void UrlEncoderLeavesUnreservedAndEncodesTheRest():
        Assert:Equals("abc-._~123", UrlEncoder:Encode("abc-._~123")).
        Assert:Equals("a%20b%26c%3Dd%2Fe", UrlEncoder:Encode("a b&c=d/e")).
        Assert:Equals("%C3%A9", UrlEncoder:Encode(codepage-convert("é", "utf-8", session:cpinternal))).
    end method.

    @Test.
    method public void FormDataEncodesPairsAndKeepsOrderAndDuplicates():
        var FormData oForm = new FormData().
        oForm:Add("name", "Jo Smith").
        oForm:Add("tag", "a&b").
        oForm:Add("tag", "c").
        Assert:Equals("name=Jo%20Smith&tag=a%26b&tag=c", oForm:Encoded()).
    end method.

    /* ---- FileBody ---- */

    @Test.
    method public void FileBodyStreamsTheWholeFileInChunks():
        var FileBody oBody = new FileBody(MakeFile("gallop-fb1.txt", "0123456789abcdefghij")).
        Assert:Equals(20, oBody:ContentLength).
        Assert:Equals("0123456789abcdefghij", Drain(oBody, 7)).
        os-delete value(cDir + "gallop-fb1.txt").
    end method.

    @Test.
    method public void FileBodyCanBeResetAndReadAgain():
        var FileBody oBody = new FileBody(MakeFile("gallop-fb2.txt", "hello")).
        Assert:Equals("hello", Drain(oBody, 2)).
        oBody:Reset().
        Assert:Equals("hello", Drain(oBody, 100)).
        os-delete value(cDir + "gallop-fb2.txt").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void MissingFileIsRejectedUpFront():
        var FileBody oBody = new FileBody(cDir + "no-such-file-gallop.bin").
    end method.

    @Test.
    method public void EmptyFileGivesAnEmptyBody():
        var FileBody oBody = new FileBody(MakeFile("gallop-fb3.txt", "")).
        Assert:Equals(0, oBody:ContentLength).
        Assert:Equals("", Drain(oBody, 10)).
        os-delete value(cDir + "gallop-fb3.txt").
    end method.

    /* ---- MultipartBody ---- */

    @Test.
    method public void MultipartBodyHasFieldsFilesAndClosingBoundary():
        var MultipartBody oMp = new MultipartBody().
        var character cText.
        var character cB.
        oMp:AddField("title", "Hi").
        oMp:AddFile("doc", MakeFile("gallop-mp1.txt", "FILEDATA"), "text/plain").
        cB = oMp:Boundary.
        Assert:Equals("multipart/form-data; boundary=" + cB, oMp:ContentType).
        cText = Drain(oMp, 13).
        Assert:IsTrue(cText begins "--" + cB + chr(13) + chr(10)).
        Assert:IsTrue(index(cText, 'Content-Disposition: form-data; name="title"' + chr(13) + chr(10) + chr(13) + chr(10) + "Hi" + chr(13) + chr(10)) > 0).
        Assert:IsTrue(index(cText, 'name="doc"; filename="gallop-mp1.txt"') > 0).
        Assert:IsTrue(index(cText, "Content-Type: text/plain" + chr(13) + chr(10) + chr(13) + chr(10) + "FILEDATA" + chr(13) + chr(10)) > 0).
        Assert:IsTrue(cText matches "*" + chr(13) + chr(10) + "--" + cB + "--" + chr(13) + chr(10)).
        os-delete value(cDir + "gallop-mp1.txt").
    end method.

    @Test.
    method public void MultipartLengthIsExactAndResetReplaysIdentically():
        var MultipartBody oMp = new MultipartBody().
        var character c1.
        oMp:AddField("a", "1").
        oMp:AddFile("f", MakeFile("gallop-mp2.txt", "xyz")).
        c1 = Drain(oMp, 5).            /* Drain asserts ContentLength = bytes produced */
        oMp:Reset().
        Assert:Equals(c1, Drain(oMp, 1000)).
        os-delete value(cDir + "gallop-mp2.txt").
    end method.

    @Test.
    method public void FilesWithoutAContentTypeAreOctetStream():
        var MultipartBody oMp = new MultipartBody().
        oMp:AddFile("f", MakeFile("gallop-mp3.bin", "x")).
        Assert:IsTrue(index(Drain(oMp, 1000), "Content-Type: application/octet-stream") > 0).
        os-delete value(cDir + "gallop-mp3.bin").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void QuoteAndLineBreakInAFieldNameAreRejected():
        var MultipartBody oMp = new MultipartBody().
        oMp:AddField('a"' + chr(13) + chr(10) + "X: y", "v").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidRequestError").
    method public void AddingAfterTheBodyHasBeenReadIsRejected():
        var MultipartBody oMp = new MultipartBody().
        oMp:AddField("a", "1").
        Drain(oMp, 100).
        oMp:AddField("b", "2").
    end method.

end class.
