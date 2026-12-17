/* An HTTP request description. Build with RequestBuilder. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.Request:

    define public property Method  as character        no-undo get. private set.
    define public property Url     as Url              no-undo get. private set.
    define public property Headers as HeaderCollection no-undo get. private set.
    /* Unknown (?) when the request has no body. */
    define public property Body    as ByteBuffer       no-undo get. set.

    constructor public Request(pcMethod as character, poUrl as Url):
        assign Method  = caps(pcMethod)
               Url     = poUrl
               Headers = new HeaderCollection().
    end constructor.

end class.
