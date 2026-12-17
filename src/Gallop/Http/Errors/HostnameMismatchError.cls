block-level on error undo, throw.

class Gallop.Http.Errors.HostnameMismatchError inherits Gallop.Http.Errors.TlsError:

    constructor public HostnameMismatchError(pcMessage as character, pcHost as character, piPort as integer, pcOpenEdgeMessage as character):
        super(pcMessage, pcHost, piPort, pcOpenEdgeMessage).
    end constructor.

end class.
