/* Scriptable ITransportFactory: hands out the FakeTransports you Add(), in order, one per Create(). */
using Gallop.Http.Support.FakeTransport.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.

block-level on error undo, throw.

class Gallop.Http.Support.FakeNetwork implements ITransportFactory:

    define private temp-table ttFake no-undo
        field seq  as integer
        field fake as Progress.Lang.Object
        index idx is primary unique seq.

    define private variable iNextSeq as integer no-undo initial 1.

    define public property CreatedCount as integer no-undo get. private set.

    method public FakeTransport Add():
        define variable oFake as FakeTransport no-undo.
        oFake = new FakeTransport().
        create ttFake.
        assign ttFake.seq  = iNextSeq
               ttFake.fake = oFake
               iNextSeq    = iNextSeq + 1.
        return oFake.
    end method.

    method public ISocketTransport Create():
        find first ttFake no-error.
        if not available ttFake then
            undo, throw new Progress.Lang.AppError("FakeNetwork: more connections created than scripted", 0).
        CreatedCount = CreatedCount + 1.
        return cast(ttFake.fake, ISocketTransport).
        finally:
            if available ttFake then delete ttFake.
        end finally.
    end method.

end class.
