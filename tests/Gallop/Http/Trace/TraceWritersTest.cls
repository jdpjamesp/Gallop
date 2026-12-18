/* The ready-made trace writers. */
using OpenEdge.Core.Assert.
using Gallop.Http.Trace.FileTraceWriter.
using Gallop.Http.Trace.LogManagerTraceWriter.

block-level on error undo, throw.

class Gallop.Http.Trace.TraceWritersTest:

    @Test.
    method public void FileWriterAppendsOneLinePerCall():
        var character cFile.
        var FileTraceWriter oW.
        var longchar lcAll.
        cFile = session:temp-directory + "gallop-trace-test.log".
        os-delete value(cFile).
        oW = new FileTraceWriter(cFile).
        oW:Write("first line").
        oW:Write("second line").
        copy-lob from file cFile to lcAll.
        os-delete value(cFile).
        Assert:IsTrue(index(string(lcAll), "first line") > 0).
        Assert:IsTrue(index(string(lcAll), "second line") > index(string(lcAll), "first line")).
    end method.

    @Test.
    method public void LogManagerWriterWritesToTheClientLog():
        var character cFile.
        var LogManagerTraceWriter oW.
        var longchar lcAll.
        cFile = session:temp-directory + "gallop-logmgr-test.log".
        os-delete value(cFile).
        assign log-manager:logfile-name   = cFile
               log-manager:log-entry-types = "4GLMessages"
               log-manager:logging-level   = 2.
        oW = new LogManagerTraceWriter().
        oW:Write("hello from gallop").
        log-manager:close-log().
        copy-lob from file cFile to lcAll.
        os-delete value(cFile).
        Assert:IsTrue(index(string(lcAll), "hello from gallop") > 0).
    end method.

end class.
