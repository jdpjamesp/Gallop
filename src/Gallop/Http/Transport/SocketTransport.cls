/* ISocketTransport over an ABL client socket, using plain blocking reads (no WAIT-FOR / events). */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.Transport.ISocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.SocketTransport implements ISocketTransport:

    define private variable hSocket as handle no-undo.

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
        /* safety net until configurable timeouts land (seconds) */
        hSocket:set-socket-option("SO-RCVTIMEO", "30") no-error.
    end method.

    method public void Write(poData as ByteBuffer):
        if poData:Size = 0 then return.
        poData:WriteTo(hSocket).
    end method.

    method public int64 Read(pmBuffer as memptr, piMaxBytes as int64):
        if not valid-handle(hSocket) or not hSocket:connected() then return 0.
        hSocket:read(pmBuffer, 1, piMaxBytes, read-available).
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
