/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The response headers or body exceed the configured limit (Client:MaxHeaderSize / MaxResponseSize). */
block-level on error undo, throw.

class Gallop.Http.Errors.ResponseTooLargeError inherits Gallop.Http.Errors.ProtocolError:

    constructor public ResponseTooLargeError(pcMessage as character):
        super(pcMessage).
    end constructor.

end class.
