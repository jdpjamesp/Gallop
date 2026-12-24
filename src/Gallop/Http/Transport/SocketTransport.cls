/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* ISocketTransport over an ABL client socket, using plain blocking reads (no WAIT-FOR / events). */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.Errors.TimeoutError.
using Gallop.Http.Errors.TlsProtocolError.
using Gallop.Http.Tls.TlsErrorFactory.
using Gallop.Http.Tls.TlsOptions.
using Gallop.Http.Transport.ISocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.SocketTransport implements ISocketTransport:

    define private variable hSocket as handle no-undo.
    define private variable iTimeoutSecs as integer no-undo.
    define private variable lTimeoutSet as logical no-undo.
    define private variable oTls as class TlsOptions no-undo.
    define private variable iConnectMs as integer no-undo.

    destructor public SocketTransport():
        Close().
    end destructor.

    method public void Configure(poTls as TlsOptions, piConnectTimeoutMs as integer):
        oTls = poTls.
        iConnectMs = maximum(piConnectTimeoutMs, 0).
    end method.

    /* The string handed to the socket's CONNECT method. Secure connections always verify the
       server and send SNI unless the TlsOptions say otherwise. */
    method public static character ConnectString(pcHost as character, piPort as integer, plSecure as logical,
                                                 poTls as TlsOptions, piConnectTimeoutMs as integer):
        define variable cStr as character no-undo.
        define variable oUse as class TlsOptions no-undo.
        cStr = substitute("-H &1 -S &2", pcHost, piPort).
        if plSecure then
        do:
            oUse = poTls.
            if not valid-object(oUse) then oUse = new TlsOptions().
            cStr = cStr + " " + oUse:ConnectOptions(pcHost).
        end.
        if piConnectTimeoutMs > 0 then cStr = cStr + " -clientConnectTimeout " + string(piConnectTimeoutMs).
        return cStr.
    end method.

    method public void Connect(pcHost as character, piPort as integer, plSecure as logical):
        define variable lOk as logical no-undo.
        define variable cMsg as character no-undo.
        define variable i as integer no-undo.
        define variable cConnect as character no-undo.

        Close().   /* never orphan a handle from an earlier Connect */
        cConnect = ConnectString(pcHost, piPort, plSecure, oTls, iConnectMs).
        create socket hSocket.
        lOk = hSocket:connect(cConnect) no-error.
        if not lOk then
        do:
            do i = 1 to error-status:num-messages:
                cMsg = cMsg + (if cMsg = "" then "" else " ") + error-status:get-message(i).
            end.
            Close().
            if plSecure and index(cMsg, "(9318)") > 0 then
                undo, throw Gallop.Http.Tls.TlsErrorFactory:From(pcHost, piPort, cMsg).
            /* OpenEdge gives the same error (9407) for refused, unreachable and timed-out connects, and
               waits out the whole ConnectTimeout in each case, so they cannot be told apart. */
            undo, throw new ConnectError(substitute("Could not connect to &1:&2 (refused, unreachable, or no answer within &3 ms)",
                                                    pcHost, piPort, (if iConnectMs > 0 then iConnectMs else 42000))).
        end.
        if not plSecure and not hSocket:connected() then
        do:
            /* On Linux a connect with -clientConnectTimeout reports success for a refused or unreachable port;
               only connected() tells. Without this the first write raises a STOP. */
            Close().
            undo, throw new ConnectError(substitute("Could not connect to &1:&2 (refused, unreachable, or no answer within &3 ms)",
                                                    pcHost, piPort, (if iConnectMs > 0 then iConnectMs else 42000))).
        end.
        if plSecure and not hSocket:connected() then
        do:
            /* OpenEdge reports success but the server dropped the handshake, as a server that
               demands a client certificate does. */
            Close().
            undo, throw new TlsProtocolError(
                substitute("TLS handshake with &1:&2 was closed by the server. It may require a client certificate (TlsOptions:ClientCertificate).", pcHost, piPort),
                pcHost, piPort, "").
        end.
        lTimeoutSet = false.
        ApplyTimeout().
    end method.

    /* SO-RCVTIMEO is in whole seconds (values 1-3 behave as ~2 s); "0" would mean "don't wait at all",
       so "no limit" is expressed as a very large value once a limit has been set. */
    method public void SetReadTimeout(piSeconds as integer):
        if maximum(piSeconds, 0) = iTimeoutSecs and lTimeoutSet then return.   /* unchanged: skip the socket-option call */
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
