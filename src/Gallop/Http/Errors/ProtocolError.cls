/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The peer sent something that is not valid HTTP (or not supported yet). */
block-level on error undo, throw.

class Gallop.Http.Errors.ProtocolError inherits Progress.Lang.AppError:

    constructor public ProtocolError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
