/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* An HTTP request description. Build with RequestBuilder. */
using Gallop.Http.Body.IBodySource.
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.Request:

    define public property Method  as character        no-undo get. private set.
    define public property Url     as Url              no-undo get. set.
    define public property Headers as HeaderCollection no-undo get. private set.
    /* Unknown (?) when the request has no body. */
    define public property Body    as ByteBuffer       no-undo get. set.

    /* Send the request line as http://host/path (for a forward proxy). Set by Client, not by callers. */
    define public property AbsoluteForm as logical no-undo initial false get. set.

    /* A streamed body (file, multipart) used instead of Body; never both. */
    define public property BodySource as IBodySource    no-undo get. set.

    constructor public Request(pcMethod as character, poUrl as Url):
        assign Method  = caps(pcMethod)
               Url     = poUrl
               Headers = new HeaderCollection().
    end constructor.

end class.
