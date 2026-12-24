/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* No data arrived within the read timeout, or the whole request exceeded its total timeout. */
block-level on error undo, throw.

class Gallop.Http.Errors.TimeoutError inherits Progress.Lang.AppError:

    constructor public TimeoutError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
