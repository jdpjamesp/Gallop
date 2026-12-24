/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Keeps idle keep-alive connections, keyed by host:port:scheme, so later requests skip the TCP/TLS
   handshake. Idle connections are bounded per host and expire. Not thread-safe (ABL sessions are
   single-threaded). */
using Gallop.Http.Tls.TlsOptions.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.

block-level on error undo, throw.

class Gallop.Http.Transport.ConnectionPool:

    define private temp-table ttIdle no-undo
        field seq       as integer
        field poolKey   as character
        field idleSince as datetime-tz
        field limitMs   as int64          /* the server's own Keep-Alive timeout hint (0 = none) */
        field transport as Progress.Lang.Object
        index idxSeq is primary unique seq
        index idxKey poolKey seq.

    define private variable oFactory as class ITransportFactory no-undo.
    define private variable iNextSeq as integer no-undo initial 1.

    define public property IdleCount as integer no-undo get. private set.

    /* Most idle connections kept per host:port:scheme; the oldest are closed beyond this. */
    define public property MaxIdlePerHost as integer no-undo initial 4
        get.
        set.

    /* An idle connection older than this is closed instead of reused (servers drop idle sockets). */
    define public property IdleTimeoutMs as int64 no-undo initial 30000
        get.
        set.

    /* Applied to every transport this pool creates. Secure connections are pooled per Tls fingerprint. */
    define public property Tls as TlsOptions no-undo get. set.
    define public property ConnectTimeoutMs as integer no-undo initial 0 get. set.

    constructor public ConnectionPool(poFactory as ITransportFactory):
        oFactory = poFactory.
    end constructor.

    destructor public ConnectionPool():
        CloseAll().
    end destructor.

    /* A connected transport: a still-fresh idle one when available, otherwise a new one. */
    method public ISocketTransport Acquire(pcHost as character, piPort as integer, plSecure as logical,
                                           output plReused as logical):
        define variable cKey as character no-undo.
        define variable oT as class ISocketTransport no-undo.
        define variable lExpired as logical no-undo.

        cKey = KeyOf(pcHost, piPort, plSecure).
        plReused = false.

        do while true:
            find last ttIdle where ttIdle.poolKey = cKey no-error.
            if not available ttIdle then leave.
            oT = cast(ttIdle.transport, ISocketTransport).
            lExpired = interval(now, ttIdle.idleSince, "milliseconds") >=
                       (if ttIdle.limitMs > 0 and ttIdle.limitMs < IdleTimeoutMs then ttIdle.limitMs else IdleTimeoutMs).
            delete ttIdle.
            IdleCount = IdleCount - 1.
            if lExpired then
                oT:Close().
            else
            do:
                plReused = true.
                return oT.
            end.
        end.

        oT = oFactory:Create().
        do on error undo, throw:
            oT:Configure(Tls, ConnectTimeoutMs).
            oT:Connect(pcHost, piPort, plSecure).
            catch e as Progress.Lang.Error:
                oT:Close().
                undo, throw e.
            end catch.
        end.
        return oT.
    end method.

    /* Hand a transport back. Only a cleanly finished, reusable one is kept; anything else is closed. */
    method public void Release(pcHost as character, piPort as integer, plSecure as logical,
                               poTransport as ISocketTransport, plReusable as logical):
        this-object:Release(pcHost, piPort, plSecure, poTransport, plReusable, 0).
    end method.

    /* As above; piIdleLimitMs (> 0) is how long the server said it keeps an idle connection open: the pool will
       not reuse the connection after that, so it is never handed out just as the proxy closes it. */
    method public void Release(pcHost as character, piPort as integer, plSecure as logical,
                               poTransport as ISocketTransport, plReusable as logical, piIdleLimitMs as int64):
        define variable cKey as character no-undo.
        define variable iCount as integer no-undo.

        if not plReusable or MaxIdlePerHost < 1 then
        do:
            poTransport:Close().
            return.
        end.

        cKey = KeyOf(pcHost, piPort, plSecure).
        create ttIdle.
        assign ttIdle.seq       = iNextSeq
               ttIdle.poolKey   = cKey
               ttIdle.idleSince = now
               ttIdle.limitMs   = piIdleLimitMs
               ttIdle.transport = poTransport
               iNextSeq         = iNextSeq + 1
               IdleCount        = IdleCount + 1.

        /* enforce the per-host cap by dropping the oldest */
        for each ttIdle where ttIdle.poolKey = cKey by ttIdle.seq:
            iCount = iCount + 1.
        end.
        do while iCount > MaxIdlePerHost:
            find first ttIdle where ttIdle.poolKey = cKey.
            cast(ttIdle.transport, ISocketTransport):Close().
            delete ttIdle.
            assign IdleCount = IdleCount - 1
                   iCount    = iCount - 1.
        end.
    end method.

    /* Close every idle connection for one host (used when one turned out to be stale). */
    method public void CloseIdle(pcHost as character, piPort as integer, plSecure as logical):
        define variable cKey as character no-undo.
        cKey = KeyOf(pcHost, piPort, plSecure).
        for each ttIdle where ttIdle.poolKey = cKey:
            cast(ttIdle.transport, ISocketTransport):Close().
            delete ttIdle.
            IdleCount = IdleCount - 1.
        end.
    end method.

    method public void CloseAll():
        for each ttIdle:
            cast(ttIdle.transport, ISocketTransport):Close().
            delete ttIdle.
        end.
        IdleCount = 0.
    end method.

    method private character KeyOf(pcHost as character, piPort as integer, plSecure as logical):
        return lc(pcHost) + ":" + string(piPort) + (if plSecure then ":s" + (if valid-object(Tls) then Tls:Fingerprint() else "") else ":p").
    end method.

end class.
