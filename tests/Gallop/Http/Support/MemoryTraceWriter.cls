/* Test helper: collects trace lines in memory. */
using Gallop.Http.Trace.ITraceWriter.

block-level on error undo, throw.

class Gallop.Http.Support.MemoryTraceWriter implements ITraceWriter:

    define private variable cLines as longchar no-undo.

    define public property Count as integer no-undo get. private set.

    method public void Write(pcLine as character):
        cLines = cLines + pcLine + chr(10).
        Count = Count + 1.
    end method.

    method public longchar AllText():
        return cLines.
    end method.

    /* True when some line contains pcText. */
    method public logical Has(pcText as character):
        return index(string(cLines), pcText) > 0.
    end method.

end class.
