/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The request cannot be sent as built (e.g. illegal header characters). */
block-level on error undo, throw.

class Gallop.Http.Errors.InvalidRequestError inherits Progress.Lang.AppError:

    constructor public InvalidRequestError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
