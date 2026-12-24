/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The redirect chain was longer than Client:MaxRedirects (probably a loop). */
block-level on error undo, throw.

class Gallop.Http.Errors.TooManyRedirectsError inherits Progress.Lang.AppError:

    constructor public TooManyRedirectsError(pcMessage as character):
        super(pcMessage, 0).
    end constructor.

end class.
