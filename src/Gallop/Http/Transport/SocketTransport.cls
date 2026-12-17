/* ISocketTransport over an ABL client socket, using plain blocking reads (no WAIT-FOR / events). */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.Errors.TimeoutError.
using Gallop.Http.Transport.ISocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.SocketTransport implements ISocketTransport:

    define private variable hSocket      as handle  no-undo.
    define private variable iTimeoutSecs as integer no-undo.
    define private variable lTimeoutSet  as logical no-undo.

    destructor public SocketTransport():
        Close().
    end destructor.

    method public void Connect(pcHost as character, piPort as integer, plSecure as logical):
        define variable lOk as logical no-undo.

        if plSecure then
            undo, throw new ConnectError("https is not supported yet (planned for phase 3)").

        Close().   /* never orphan a handle from an earlier Connect */
        create socket hSocket.
        lOk = hSocket:connect(substitute("-H &1 -S &2", pcHost, piPort)) no-error.
        if not lOk then
        do:
            Close().
            undo, throw new ConnectError(substitute("Could not connect to &1:&2", pcHost, piPort)).
        end.
        lTimeoutSet = false.
        ApplyTimeout().
    end method.

    /* SO-RCVTIMEO is in whole seconds (values 1-3 behave as ~2 s); "0" would mean "don't wait at all",
       so "no limit" is expressed as a very large value once a limit has been set. */
    method public void SetReadTimeout(piSeconds as integer):
        iTimeoutSecs = maximum(piSeconds, 0).
        ApplyTimeout().
    end method.

    method private void ApplyTimeout():
        if not valid-handle(hSocket) then return.
        if iTimeoutSecs = 0 and not lTimeoutSet then return.
        hSocket:set-socket-option("SO-RCVTIMEO", string(if iTimeoutSecs > 0 then iTimeoutSecs else 86400)) no-error.
        lTimeoutSet = true.
    end method.

    method public void Write(poData as ByteBuffer):
        if poData:Size = 0 then return.
        poData:WriteTo(hSocket).
    end method.

    method public int64 Read(pmBuffer as memptr, piMaxBytes as int64):
        if not valid-handle(hSocket) or not hSocket:connected() then return 0.
        hSocket:read(pmBuffer, 1, piMaxBytes, read-available).
        if hSocket:bytes-read = 0 and hSocket:connected() then
            /* nothing arrived but the peer has not closed: the receive timeout expired */
            undo, throw new TimeoutError(substitute("No data received for &1 seconds", iTimeoutSecs)).
        return hSocket:bytes-read.
    end method.

    method public void Close():
        if valid-handle(hSocket) then
        do:
            if hSocket:connected() then hSocket:disconnect() no-error.
            delete object hSocket no-error.
        end.
        hSocket = ?.
    end method.

end class.
