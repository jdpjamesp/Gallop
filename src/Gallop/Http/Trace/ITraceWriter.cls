/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Receives Gallop's debug trace, one line per call (see Client:Trace). */
interface Gallop.Http.Trace.ITraceWriter:

    method public void Write(pcLine as character).

end interface.
