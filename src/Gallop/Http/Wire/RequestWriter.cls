/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Serialises a Request to HTTP/1.1 wire bytes. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Request.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Version.
using Gallop.Http.Errors.InvalidRequestError.

block-level on error undo, throw.

class Gallop.Http.Wire.RequestWriter:

    /* Closes the connection after the response (no keep-alive). */
    method public static ByteBuffer Write(poRequest as Request):
        return Gallop.Http.Wire.RequestWriter:Write(poRequest, false).
    end method.

    /* plKeepAlive: leave the connection open (HTTP/1.1 default, so no Connection header is sent). */
    method public static ByteBuffer Write(poRequest as Request, plKeepAlive as logical):
        define variable oHead as class ByteBuffer no-undo.
        define variable oOut as class ByteBuffer no-undo.
        oHead = Gallop.Http.Wire.RequestWriter:WriteHead(poRequest, plKeepAlive).
        if not valid-object(poRequest:Body) or poRequest:Body:Size = 0 then return oHead.
        oOut = new ByteBuffer(oHead:Size + poRequest:Body:Size).
        oOut:AppendBuffer(oHead).
        oOut:AppendBuffer(poRequest:Body).
        delete object oHead.
        return oOut.
    end method.

    /* Request line and headers only (the body, inline or streamed, is sent separately). */
    method public static ByteBuffer WriteHead(poRequest as Request, plKeepAlive as logical):
        define variable oHeaders as class HeaderCollection no-undo.
        define variable cHead as character no-undo.
        define variable cCrLf as character no-undo.
        define variable i as integer no-undo.
        define variable lBody as logical no-undo.
        define variable oOut as class ByteBuffer no-undo.

        cCrLf    = chr(13) + chr(10).
        oHeaders = poRequest:Headers.
        lBody    = (valid-object(poRequest:Body) and poRequest:Body:Size > 0)
                   or (valid-object(poRequest:BodySource) and poRequest:BodySource:ContentLength > 0).

        cHead = CheckedMethod(poRequest:Method) + " "
              + (if poRequest:AbsoluteForm then poRequest:Url:Scheme + "://" + poRequest:Url:HostHeader else "")
              + poRequest:Url:PathAndQuery + " HTTP/1.1" + cCrLf.
        if not oHeaders:Has("Host") then
            cHead = cHead + "Host: " + poRequest:Url:HostHeader + cCrLf.

        do i = 1 to oHeaders:Count:
            if oHeaders:NameAt(i) begins "Content-Length" and length(oHeaders:NameAt(i)) = 14 then next.
            cHead = cHead + CheckedName(oHeaders:NameAt(i)) + ": " + CheckedValue(oHeaders:ValueAt(i)) + cCrLf.
        end.

        if not oHeaders:Has("User-Agent")      then cHead = cHead + "User-Agent: Gallop/" + Gallop.Version:Current + cCrLf.
        if not oHeaders:Has("Accept")          then cHead = cHead + "Accept: */*" + cCrLf.
        if not oHeaders:Has("Accept-Encoding") then cHead = cHead + "Accept-Encoding: identity" + cCrLf.
        if not oHeaders:Has("Connection") and not plKeepAlive then
            cHead = cHead + "Connection: close" + cCrLf.

        if lBody then
            cHead = cHead + "Content-Length: "
                  + string(if valid-object(poRequest:BodySource) then poRequest:BodySource:ContentLength else poRequest:Body:Size) + cCrLf.
        else if lookup(poRequest:Method, "POST,PUT,PATCH") > 0 then
            cHead = cHead + "Content-Length: 0" + cCrLf.

        cHead = cHead + cCrLf.

        oOut = new ByteBuffer(length(cHead, "RAW")).
        oOut:AppendLongchar(cHead, "utf-8").
        return oOut.
    end method.

    /* RFC 9110 token: letters, digits and !#$%&'*+-.^_`|~ only, so no space or line break can reach the request line. */
    method private static character CheckedMethod(pcMethod as character):
        define variable i as integer no-undo.
        if pcMethod = "" or pcMethod = ? then
            undo, throw new InvalidRequestError("Request method is empty").
        do i = 1 to length(pcMethod):
            if index("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!#$%&'*+-.^_`|~~", substring(pcMethod, i, 1)) = 0 then
                undo, throw new InvalidRequestError("Illegal character in request method").
        end.
        return pcMethod.
    end method.

    method private static character CheckedName(pcName as character):
        define variable i as integer no-undo.
        if pcName = "" or pcName = ? then
            undo, throw new InvalidRequestError("Header name is empty").
        do i = 1 to length(pcName):
            if asc(substring(pcName, i, 1)) <= 32 or asc(substring(pcName, i, 1)) = 127
               or index(":()<>@,;\/[]?={}~"", substring(pcName, i, 1)) > 0 then
                undo, throw new InvalidRequestError(substitute("Illegal character in header name: &1", pcName)).
        end.
        return pcName.
    end method.

    method private static character CheckedValue(pcValue as character):
        if pcValue = ? then return "".
        if index(pcValue, chr(13)) > 0 or index(pcValue, chr(10)) > 0 then
            undo, throw new InvalidRequestError("Header value contains a line break").
        return pcValue.
    end method.

end class.
