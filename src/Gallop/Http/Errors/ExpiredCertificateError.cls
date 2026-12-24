/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
block-level on error undo, throw.

class Gallop.Http.Errors.ExpiredCertificateError inherits Gallop.Http.Errors.TlsError:

    constructor public ExpiredCertificateError(pcMessage as character, pcHost as character, piPort as integer, pcOpenEdgeMessage as character):
        super(pcMessage, pcHost, piPort, pcOpenEdgeMessage).
    end constructor.

end class.
