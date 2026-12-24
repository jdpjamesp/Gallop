/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* A request body produced in pieces, so large uploads never sit in memory whole. */
using Gallop.Http.ByteBuffer.

interface Gallop.Http.Body.IBodySource:

    /* Total bytes the body will produce (sent as Content-Length). */
    define public property ContentLength as int64 no-undo get.

    /* Content-Type to send, or blank for none. */
    define public property ContentType as character no-undo get.

    /* Start again from the first byte (used for redirects and retries). */
    method public void Reset().

    /* Append up to piMax bytes to poOut; returns the count, 0 once the body is finished. */
    method public int64 ReadChunk(poOut as ByteBuffer, piMax as int64).

end interface.
