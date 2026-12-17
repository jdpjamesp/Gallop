/* Fluent construction of a Request:  RequestBuilder:Post(url):Header(n, v):Body(text, type):Build() */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Request.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.RequestBuilder:

    define private variable oRequest as Request no-undo.

    constructor private RequestBuilder(pcMethod as character, pcUrl as character):
        oRequest = new Request(pcMethod, Url:Parse(pcUrl)).
    end constructor.

    method public static RequestBuilder Get(pcUrl as character):
        return new RequestBuilder("GET", pcUrl).
    end method.

    method public static RequestBuilder Post(pcUrl as character):
        return new RequestBuilder("POST", pcUrl).
    end method.

    method public static RequestBuilder Put(pcUrl as character):
        return new RequestBuilder("PUT", pcUrl).
    end method.

    method public static RequestBuilder Patch(pcUrl as character):
        return new RequestBuilder("PATCH", pcUrl).
    end method.

    method public static RequestBuilder Delete(pcUrl as character):
        return new RequestBuilder("DELETE", pcUrl).
    end method.

    method public static RequestBuilder Head(pcUrl as character):
        return new RequestBuilder("HEAD", pcUrl).
    end method.

    method public static RequestBuilder Options(pcUrl as character):
        return new RequestBuilder("OPTIONS", pcUrl).
    end method.

    /* Replaces any earlier header of the same name. */
    method public RequestBuilder Header(pcName as character, pcValue as character):
        oRequest:Headers:Set(pcName, pcValue).
        return this-object.
    end method.

    /* Text body, sent UTF-8 encoded. */
    method public RequestBuilder Body(plcText as longchar, pcContentType as character):
        define variable oBuf as ByteBuffer no-undo.
        oBuf = new ByteBuffer().
        oBuf:AppendLongchar(plcText, "utf-8").
        return Body(oBuf, pcContentType).
    end method.

    method public RequestBuilder Body(poBytes as ByteBuffer, pcContentType as character):
        oRequest:Body = poBytes.
        if pcContentType <> ? and pcContentType <> "" then
            oRequest:Headers:Set("Content-Type", pcContentType).
        return this-object.
    end method.

    method public Request Build():
        return oRequest.
    end method.

end class.
