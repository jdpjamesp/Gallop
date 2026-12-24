/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The TCP connection could not be established. */
block-level on error undo, throw.

class Gallop.Http.Errors.ConnectError inherits Progress.Lang.AppError:

    constructor public ConnectError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
