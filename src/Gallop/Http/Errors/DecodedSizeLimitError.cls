/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Decompressing a body would exceed the configured limit (a decompression bomb, or a limit set too low). */
block-level on error undo, throw.

class Gallop.Http.Errors.DecodedSizeLimitError inherits Gallop.Http.Errors.DecompressionError:

    constructor public DecodedSizeLimitError(pcMessage as character):
        super(pcMessage).
    end constructor.

end class.
