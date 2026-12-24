/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The server certificate chain does not lead to a CA in OpenEdge's certificate store. */
block-level on error undo, throw.

class Gallop.Http.Errors.UntrustedCertificateError inherits Gallop.Http.Errors.TlsError:

    /* File OpenEdge looked for, e.g. ee64a828.0 (the issuer's subject hash). */
    define public property IssuerFile as character no-undo get. protected set.
    define public property StorePath as character no-undo get. protected set.

    constructor public UntrustedCertificateError(pcMessage as character, pcHost as character, piPort as integer,
                                                 pcOpenEdgeMessage as character, pcIssuerFile as character, pcStorePath as character):
        super(pcMessage, pcHost, piPort, pcOpenEdgeMessage).
        IssuerFile = pcIssuerFile.
        StorePath = pcStorePath.
    end constructor.

end class.
