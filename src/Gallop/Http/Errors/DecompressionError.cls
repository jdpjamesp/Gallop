/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* A compressed response body (gzip/deflate) is corrupt, truncated or fails its checksum. */
block-level on error undo, throw.

class Gallop.Http.Errors.DecompressionError inherits Gallop.Http.Errors.ProtocolError:

    constructor public DecompressionError(pcMessage as character):
        super(pcMessage).
    end constructor.

end class.
