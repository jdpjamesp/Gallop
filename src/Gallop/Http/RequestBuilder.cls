/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Fluent construction of a Request:  RequestBuilder:Post(url):Header(n, v):Body(text, type):Build() */
using Gallop.Http.Body.FileBody.
using Gallop.Http.Body.FormData.
using Gallop.Http.Body.IBodySource.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Body.UrlEncoder.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Request.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Url.
using Progress.Json.ObjectModel.JsonConstruct.

block-level on error undo, throw.

class Gallop.Http.RequestBuilder:

    define private variable oRequest as class Request no-undo.

    constructor private RequestBuilder(pcMethod as character, pcUrl as character):
        oRequest = new Request(pcMethod, Gallop.Http.Url:Parse(pcUrl)).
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
        define variable oBuf as class ByteBuffer no-undo.
        oBuf = new ByteBuffer().
        oBuf:AppendLongchar(plcText, "utf-8").
        return Body(oBuf, pcContentType).
    end method.

    method public RequestBuilder Body(poBytes as ByteBuffer, pcContentType as character):
        assign oRequest:Body       = poBytes
               oRequest:BodySource = ?.   /* the last body call wins: never both */
        if pcContentType <> ? and pcContentType <> "" then
            oRequest:Headers:Set("Content-Type", pcContentType).
        return this-object.
    end method.

    method private void DefaultType(pcContentType as character):
        if pcContentType <> ? and pcContentType <> "" and not oRequest:Headers:Has("Content-Type") then
            oRequest:Headers:Set("Content-Type", pcContentType).
    end method.

    /* Authorization: Basic base64(user:password), credentials UTF-8 encoded. */
    method public RequestBuilder Basic(pcUser as character, pcPassword as character):
        define variable mRaw as memptr no-undo.
        define variable lcIn as longchar no-undo.
        do on error undo, throw:
            lcIn = pcUser + ":" + pcPassword.
            copy-lob from lcIn to mRaw convert target codepage "utf-8".
            oRequest:Headers:Set("Authorization", "Basic " + string(base64-encode(mRaw))).
            finally:
                set-size(mRaw) = 0.
            end finally.
        end.
        return this-object.
    end method.

    method public RequestBuilder Bearer(pcToken as character):
        oRequest:Headers:Set("Authorization", "Bearer " + pcToken).
        return this-object.
    end method.

    /* JSON text body (Content-Type application/json unless you set one). */
    method public RequestBuilder Json(poJson as JsonConstruct):
        define variable lcText as longchar no-undo.
        if type-of(poJson, Progress.Json.ObjectModel.JsonObject) then
            cast(poJson, Progress.Json.ObjectModel.JsonObject):Write(lcText, false).
        else
            cast(poJson, Progress.Json.ObjectModel.JsonArray):Write(lcText, false).
        Body(lcText, ?).
        DefaultType("application/json").
        return this-object.
    end method.

    method public RequestBuilder Form(poForm as FormData):
        Body(poForm:Encoded(), ?).
        DefaultType("application/x-www-form-urlencoded").
        return this-object.
    end method.

    /* Streams a multipart/form-data body (files are read from disk while sending). */
    method public RequestBuilder Multipart(poBody as MultipartBody):
        return Source(poBody).
    end method.

    /* Streams a file from disk as the whole body. */
    method public RequestBuilder File(pcPath as character, pcContentType as character):
        define variable oFile as class FileBody no-undo.
        oFile = new FileBody(pcPath, pcContentType).
        return Source(oFile).
    end method.

    method public RequestBuilder Source(poSource as IBodySource):
        oRequest:Body = ?.
        oRequest:BodySource = poSource.
        DefaultType(poSource:ContentType).
        return this-object.
    end method.

    /* Appends an encoded name=value to the query string. */
    method public RequestBuilder Query(pcName as character, pcValue as character):
        oRequest:Url = oRequest:Url:WithQueryPair(Gallop.Http.Body.UrlEncoder:Encode(pcName) + "=" + Gallop.Http.Body.UrlEncoder:Encode(pcValue)).
        return this-object.
    end method.

    method public Request Build():
        return oRequest.
    end method.

end class.
