/* In-memory ISocketTransport. Queue chunks with Enqueue(); each Read returns bytes from the
   front chunk only, so tests can script exactly how the "network" splits the response.
   ASCII chunks only. Doubles as its own factory. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.TimeoutError.
using Gallop.Http.Tls.TlsOptions.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.

block-level on error undo, throw.

class Gallop.Http.Support.FakeTransport implements ISocketTransport, ITransportFactory:

    define private temp-table ttChunk no-undo
        field seq  as integer
        field data as character
        field isTimeout as logical
        field isHex as logical
        index idx is primary unique seq.

    define private variable iNextSeq as integer no-undo initial 1.

    define public property Sent       as ByteBuffer no-undo get. private set.
    define public property Host       as character  no-undo get. private set.
    define public property Port       as integer    no-undo get. private set.
    define public property Secure     as logical    no-undo get. private set.
    define public property IsOpen     as logical    no-undo get. private set.
    define public property CloseCount as integer    no-undo get. private set.
    define public property ReadCount  as integer    no-undo get. private set.
    define public property ConnectCount as integer  no-undo get. private set.
    /* last value passed to SetReadTimeout (seconds, 0 = none) */
    define public property ReadTimeoutSeconds as integer no-undo initial -1 get. private set.
    /* simulated network latency: each Read first pauses this long (seconds) */
    define public property ReadDelaySeconds as decimal no-undo get. set.

    /* what Configure() last received */
    define public property ConfiguredTls as TlsOptions no-undo get. private set.
    define public property ConfiguredConnectTimeoutMs as integer no-undo initial -1 get. private set.

    constructor public FakeTransport():
        Sent = new ByteBuffer().
    end constructor.

    method public void Enqueue(pcData as character):
        create ttChunk.
        assign ttChunk.seq  = iNextSeq
               ttChunk.data = pcData
               iNextSeq     = iNextSeq + 1.
    end method.

    /* Queue binary bytes given as hex digits (e.g. a gzip body); at most 32000 bytes per chunk. */
    method public void EnqueueHex(pcHex as character):
        create ttChunk.
        assign ttChunk.seq   = iNextSeq
               ttChunk.data  = pcHex
               ttChunk.isHex = true
               iNextSeq      = iNextSeq + 1.
    end method.

    /* The next Read raises a TimeoutError, as a socket whose idle limit expired would. */
    method public void EnqueueTimeout():
        create ttChunk.
        assign ttChunk.seq       = iNextSeq
               ttChunk.isTimeout = true
               iNextSeq          = iNextSeq + 1.
    end method.

    method public void SetReadTimeout(piSeconds as integer):
        ReadTimeoutSeconds = piSeconds.
    end method.

    method public void Configure(poTls as TlsOptions, piConnectTimeoutMs as integer):
        ConfiguredTls = poTls.
        ConfiguredConnectTimeoutMs = piConnectTimeoutMs.
    end method.

    method public ISocketTransport Create():
        return this-object.
    end method.

    method public void Connect(pcHost as character, piPort as integer, plSecure as logical):
        assign Host = pcHost  Port = piPort  Secure = plSecure  IsOpen = true
               ConnectCount = ConnectCount + 1.
    end method.

    method public void Write(poData as ByteBuffer):
        Sent:AppendBuffer(poData).
    end method.

    method public int64 Read(pmBuffer as memptr, piMaxBytes as int64):
        define variable iTake as int64 no-undo.
        ReadCount = ReadCount + 1.
        if ReadDelaySeconds > 0 then pause ReadDelaySeconds no-message.
        find first ttChunk no-error.
        if not available ttChunk then return 0. /* EOF */
        if ttChunk.isTimeout then
        do:
            delete ttChunk.
            undo, throw new TimeoutError("Read timed out (fake)").
        end.
        if ttChunk.isHex then
        do:
            iTake = minimum(piMaxBytes, length(ttChunk.data) / 2).
            put-bytes(pmBuffer, 1) = hex-decode(substring(ttChunk.data, 1, iTake * 2)).
            if iTake * 2 = length(ttChunk.data) then
                delete ttChunk.
            else
                ttChunk.data = substring(ttChunk.data, iTake * 2 + 1).
            return iTake.
        end.
        iTake = minimum(piMaxBytes, length(ttChunk.data, "RAW")).
        put-string(pmBuffer, 1, iTake) = substring(ttChunk.data, 1, iTake).
        if iTake = length(ttChunk.data, "RAW") then
            delete ttChunk.
        else
            ttChunk.data = substring(ttChunk.data, iTake + 1).
        return iTake.
    end method.

    method public void Close():
        assign IsOpen = false  CloseCount = CloseCount + 1.
    end method.

end class.
