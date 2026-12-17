block-level on error undo, throw.

class Gallop.Http.Errors.TlsProtocolError inherits Gallop.Http.Errors.TlsError:

    constructor public TlsProtocolError(pcMessage as character, pcHost as character, piPort as integer, pcOpenEdgeMessage as character):
        super(pcMessage, pcHost, piPort, pcOpenEdgeMessage).
    end constructor.

end class.
