/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The URL is malformed or uses an unsupported scheme. */
block-level on error undo, throw.

class Gallop.Http.Errors.InvalidUrlError inherits Progress.Lang.AppError:

    constructor public InvalidUrlError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
