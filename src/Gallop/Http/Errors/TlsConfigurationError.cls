block-level on error undo, throw.

class Gallop.Http.Errors.TlsConfigurationError inherits Gallop.Http.Errors.TlsError:

    constructor public TlsConfigurationError(pcMessage as character, pcHost as character, piPort as integer, pcOpenEdgeMessage as character):
        super(pcMessage, pcHost, piPort, pcOpenEdgeMessage).
    end constructor.

end class.
