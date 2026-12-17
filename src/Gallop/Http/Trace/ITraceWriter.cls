/* Receives Gallop's debug trace, one line per call (see Client:Trace). */
interface Gallop.Http.Trace.ITraceWriter:

    method public void Write(pcLine as character).

end interface.
