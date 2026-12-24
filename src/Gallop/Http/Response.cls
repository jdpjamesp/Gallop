/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* A received HTTP response. Non-2xx statuses are ordinary responses, not errors. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Url.
using Progress.Json.ObjectModel.JsonConstruct.
using Progress.Json.ObjectModel.ObjectModelParser.

block-level on error undo, throw.

class Gallop.Http.Response:

    define public property StatusCode   as integer          no-undo get. private set.
    define public property ReasonPhrase as character        no-undo get. private set.
    define public property Headers      as HeaderCollection no-undo get. private set.
    define public property Body         as ByteBuffer       no-undo get. private set.

    /* The headers exactly as received. Equal to Headers unless the body was decoded: then Headers is the
       decoded view (Content-Encoding and Content-Length removed) and RawHeaders still has everything. */
    define public property RawHeaders as HeaderCollection no-undo get. private set.

    /* Trailer fields of a chunked response, all of them. Those that cannot affect how the response is handled are also in
       Headers; framing, auth, cookie and payload trailers are only here (RFC 9110 6.5.1). */
    define public property Trailers as HeaderCollection no-undo
        get.
        set.

    /* True when Gallop decompressed the body (gzip/deflate). */
    define public property WasDecoded as logical no-undo get. private set.

    /* The URL that produced this response (the last one, after any redirects). */
    define public property Url as Url no-undo
        get.
        set.

    define public property IsSuccess as logical no-undo
        get():
            return StatusCode >= 200 and StatusCode < 300.
        end get.

    constructor public Response(piStatus as integer, pcReason as character,
                                poHeaders as HeaderCollection, poBody as ByteBuffer):
        assign StatusCode   = piStatus
               ReasonPhrase = pcReason
               Headers      = poHeaders
               Body         = poBody
               RawHeaders   = poHeaders
               Trailers     = new HeaderCollection().
    end constructor.

    /* A decoded response: poHeaders is the decoded view, poRawHeaders what the server sent. */
    constructor public Response(piStatus as integer, pcReason as character,
                                poHeaders as HeaderCollection, poBody as ByteBuffer,
                                poRawHeaders as HeaderCollection):
        this-object(piStatus, pcReason, poHeaders, poBody).
        assign RawHeaders = poRawHeaders
               WasDecoded = true.
    end constructor.

    /* Body decoded using the Content-Type charset (UTF-8 when absent). */
    method public longchar AsLongchar():
        return Body:AsLongchar(Charset()).
    end method.

    /* As AsLongchar, for bodies known to fit in a CHARACTER. */
    method public character AsText():
        return string(AsLongchar()).
    end method.

    method public JsonConstruct AsJson():
        define variable oParser as class ObjectModelParser no-undo.
        oParser = new ObjectModelParser().
        return oParser:Parse(AsLongchar()).
    end method.

    method public void SaveToFile(pcFile as character):
        Body:SaveTo(pcFile).
    end method.

    method private character Charset():
        define variable cType as character no-undo.
        define variable iPos as integer no-undo.
        define variable cCs as character no-undo.
        cType = Headers:Get("Content-Type").
        if cType = ? then return "utf-8".
        iPos = index(lc(cType), "charset=").
        if iPos = 0 then return "utf-8".
        cCs = substring(cType, iPos + 8).
        if index(cCs, ";") > 0 then cCs = substring(cCs, 1, index(cCs, ";") - 1).
        cCs = trim(trim(cCs), '"').
        return OpenEdgeCodepage(cCs).
    end method.

    /* Map an IANA charset name from Content-Type to the name OpenEdge's convmap knows. */
    method private character OpenEdgeCodepage(pcCharset as character):
        define variable cCs as character no-undo.
        cCs = lc(pcCharset).
        if cCs = "" then return "utf-8".
        if cCs = "us-ascii" or cCs = "ascii" then return "iso8859-1". /* ASCII is a subset */
        if cCs begins "iso-8859-" then return "iso8859-" + substring(cCs, 10).
        if cCs begins "windows-" then return substring(cCs, 9).
        return cCs.
    end method.

end class.
