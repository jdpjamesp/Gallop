/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* A TLS/SSL failure while connecting to a secure host. */
block-level on error undo, throw.

class Gallop.Http.Errors.TlsError inherits Gallop.Http.Errors.ConnectError:

    define public property Host as character no-undo get. protected set.
    define public property Port as integer no-undo get. protected set.
    /* The untouched text OpenEdge raised, for logs and support. */
    define public property OpenEdgeMessage as character no-undo get. protected set.

    constructor public TlsError(pcMessage as character, pcHost as character, piPort as integer, pcOpenEdgeMessage as character):
        super(pcMessage).
        Host = pcHost.
        Port = piPort.
        OpenEdgeMessage = pcOpenEdgeMessage.
    end constructor.

end class.
