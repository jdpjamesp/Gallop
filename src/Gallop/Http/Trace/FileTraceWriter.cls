/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Trace sink that appends lines to a file (opened and closed per line, so nothing stays open between requests). */
using Gallop.Http.Trace.ITraceWriter.

block-level on error undo, throw.

class Gallop.Http.Trace.FileTraceWriter implements ITraceWriter:

    define private variable cFile as character no-undo.

    constructor public FileTraceWriter(pcFile as character):
        cFile = pcFile.
    end constructor.

    method public void Write(pcLine as character):
        do on error undo, throw:
            output to value(cFile) append unbuffered.
            put unformatted iso-date(now) " " pcLine skip.
            finally:
                output close.
            end finally.
        end.
    end method.

end class.
