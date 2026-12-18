using OpenEdge.Core.Assert.
using Gallop.Http.Body.FormData.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Request.
using Gallop.Http.RequestBuilder.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.RequestBuilderTest:

    @Test.
    method public void BasicAuthEncodesUserAndPasswordAsUtf8Base64():
        var Request oReq.
        oReq = RequestBuilder:Get("http://h/"):Basic("Aladdin", "open sesame"):Build().
        Assert:Equals("Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==", oReq:Headers:Get("Authorization")).
    end method.

    @Test.
    method public void BasicAuthHandlesNonAsciiCredentials():
        var Request oReq.
        oReq = RequestBuilder:Get("http://h/"):Basic("user", codepage-convert("pässword", session:cpinternal, "utf-8")):Build().
        Assert:IsTrue(oReq:Headers:Get("Authorization") begins "Basic ").
    end method.

    @Test.
    method public void BearerAuthSetsTheTokenVerbatim():
        var Request oReq.
        oReq = RequestBuilder:Get("http://h/"):Bearer("abc.def.ghi"):Build().
        Assert:Equals("Bearer abc.def.ghi", oReq:Headers:Get("Authorization")).
    end method.

    @Test.
    method public void JsonBodyIsSerialisedWithContentType():
        var Request oReq.
        var JsonObject oJson = new JsonObject().
        oJson:Add("a", 1).
        oJson:Add("b", "x").
        oReq = RequestBuilder:Post("http://h/"):Json(oJson):Build().
        Assert:Equals("application/json", oReq:Headers:Get("Content-Type")).
        Assert:Equals('~{"a":1,"b":"x"~}', oReq:Body:AsCharacter()).
    end method.

    @Test.
    method public void FormBodyIsUrlEncoded():
        var Request oReq.
        var FormData oForm = new FormData().
        oForm:Add("q", "a b").
        oForm:Add("n", "1&2").
        oReq = RequestBuilder:Post("http://h/"):Form(oForm):Build().
        Assert:Equals("application/x-www-form-urlencoded", oReq:Headers:Get("Content-Type")).
        Assert:Equals("q=a%20b&n=1%262", oReq:Body:AsCharacter()).
    end method.

    @Test.
    method public void MultipartBodyIsAStreamWithItsBoundaryContentType():
        var Request oReq.
        var MultipartBody oMp = new MultipartBody().
        oMp:AddField("a", "1").
        oReq = RequestBuilder:Post("http://h/"):Multipart(oMp):Build().
        Assert:Equals(oMp:ContentType, oReq:Headers:Get("Content-Type")).
        Assert:IsTrue(valid-object(oReq:BodySource)).
        Assert:IsFalse(valid-object(oReq:Body)).
    end method.

    @Test.
    method public void FileBodyIsAStreamWithTheGivenContentType():
        var Request oReq.
        oReq = RequestBuilder:Put("http://h/f"):File("README.md", "text/markdown"):Build().
        Assert:Equals("text/markdown", oReq:Headers:Get("Content-Type")).
        Assert:IsTrue(valid-object(oReq:BodySource)).
    end method.

    @Test.
    method public void ALaterBodyReplacesAnEarlierFileSource():
        var Request oReq.
        oReq = RequestBuilder:Put("http://h/f"):File("README.md", "text/markdown"):Body("later", "text/plain"):Build().
        Assert:IsFalse(valid-object(oReq:BodySource)).
        Assert:Equals("later", oReq:Body:AsCharacter()).
    end method.

    @Test.
    method public void ALaterFileSourceReplacesAnEarlierBody():
        var Request oReq.
        oReq = RequestBuilder:Put("http://h/f"):Body("earlier", "text/plain"):File("README.md", "text/markdown"):Build().
        Assert:IsTrue(valid-object(oReq:BodySource)).
        Assert:IsFalse(valid-object(oReq:Body) and oReq:Body:Size > 0).
    end method.

    @Test.
    method public void ExplicitHeaderBeatsTheBodyContentType():
        var Request oReq.
        oReq = RequestBuilder:Post("http://h/"):Header("Content-Type", "application/vnd.x+json")
                   :Json(new JsonObject()):Build().
        Assert:Equals("application/vnd.x+json", oReq:Headers:Get("Content-Type")).
    end method.

    @Test.
    method public void QueryParametersAreEncodedAndAppended():
        var Request oReq.
        oReq = RequestBuilder:Get("http://h/p?x=1"):Query("a b", "c&d"):Build().
        Assert:Equals("/p?x=1&a%20b=c%26d", oReq:Url:PathAndQuery).
    end method.

end class.
