/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Trace sink that writes to the OpenEdge log (LOG-MANAGER:WRITE-MESSAGE), so it follows -clientlog / the
   AppServer log settings you already use. */
using Gallop.Http.Trace.ITraceWriter.

block-level on error undo, throw.

class Gallop.Http.Trace.LogManagerTraceWriter implements ITraceWriter:

    method public void Write(pcLine as character):
        log-manager:write-message(pcLine, "Gallop").
    end method.

end class.
