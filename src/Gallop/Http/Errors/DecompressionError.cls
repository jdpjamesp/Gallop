/* A compressed response body (gzip/deflate) is corrupt, truncated or fails its checksum. */
block-level on error undo, throw.

class Gallop.Http.Errors.DecompressionError inherits Gallop.Http.Errors.ProtocolError:

    constructor public DecompressionError(pcMessage as character):
        super(pcMessage).
    end constructor.

end class.
