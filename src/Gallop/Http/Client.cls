/* Synchronous HTTP client with keep-alive connection reuse. */
using Gallop.Http.Request.
using Gallop.Http.Response.
using Gallop.Http.Transport.ConnectionPool.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.
using Gallop.Http.Transport.SocketTransportFactory.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Http.Wire.ResponseParser.

block-level on error undo, throw.

class Gallop.Http.Client:

    /* Bytes requested per socket read. */
    define public property ReadBufferSize as integer no-undo initial 65536
        get.
        set.

    /* Reuse connections between requests (HTTP/1.1 persistent connections). */
    define public property KeepAlive as logical no-undo initial true
        get.
        set.

    /* Idle-connection settings (MaxIdlePerHost, IdleTimeoutMs). */
    define public property Pool as ConnectionPool no-undo
        get.
        private set.

    constructor public Client():
        Pool = new ConnectionPool(new SocketTransportFactory()).
    end constructor.

    constructor public Client(poFactory as ITransportFactory):
        Pool = new ConnectionPool(poFactory).
    end constructor.

    destructor public Client():
        Close().
    end destructor.

    /* Close idle connections. The client stays usable; later requests simply reconnect. */
    method public void Close():
        if valid-object(Pool) then Pool:CloseAll().
    end method.

    method public Response Execute(poRequest as Request):
        define variable oResp  as Response no-undo.
        define variable lRetry as logical  no-undo.

        oResp = Attempt(poRequest, output lRetry).
        if lRetry then
        do:
            /* a pooled connection had died quietly: drop its idle siblings and go again, fresh */
            Pool:CloseIdle(poRequest:Url:Host, poRequest:Url:Port, poRequest:Url:IsSecure).
            oResp = Attempt(poRequest, output lRetry).
        end.
        return oResp.
    end method.

    /* One try. plRetry is set (and ? returned) only when a reused connection of an idempotent request
       turned out dead before any response byte arrived; that is safe to repeat. */
    method private Response Attempt(poRequest as Request, output plRetry as logical):
        define variable oTransport as ISocketTransport no-undo.
        define variable oParser    as ResponseParser   no-undo.
        define variable mBuf       as memptr           no-undo.
        define variable iRead      as int64            no-undo.
        define variable lReused    as logical          no-undo.
        define variable lKeep      as logical          no-undo.
        define variable lGotBytes  as logical          no-undo.
        define variable lPoolIt    as logical          no-undo.
        define variable lRetryable as logical          no-undo.

        plRetry = false.
        lKeep = KeepAlive and not WantsClose(poRequest).
        oTransport = Pool:Acquire(poRequest:Url:Host, poRequest:Url:Port, poRequest:Url:IsSecure, output lReused).
        lRetryable = lReused and IsIdempotent(poRequest:Method).

        /* Whatever happens below, the buffer is freed and the transport is pooled or closed. */
        do on error undo, throw:
            oParser = new ResponseParser(poRequest:Method = "HEAD").
            set-size(mBuf) = ReadBufferSize.

            do on error undo, throw:
                oTransport:Write(RequestWriter:Write(poRequest, lKeep)).
                catch e as Progress.Lang.Error:
                    if lRetryable then
                    do:
                        plRetry = true.
                        return ?.
                    end.
                    undo, throw e.
                end catch.
            end.

            do while not oParser:IsComplete:
                iRead = oTransport:Read(mBuf, ReadBufferSize).
                if iRead = 0 then
                do:
                    if lRetryable and not lGotBytes then
                    do:
                        plRetry = true.
                        return ?.
                    end.
                    oParser:Finish().
                end.
                else
                do:
                    lGotBytes = true.
                    oParser:Feed(mBuf, iRead).
                end.
            end.

            lPoolIt = lKeep and oParser:IsReusable.
            finally:
                set-size(mBuf) = 0.
                if lPoolIt then
                    Pool:Release(poRequest:Url:Host, poRequest:Url:Port, poRequest:Url:IsSecure, oTransport, true).
                else
                    oTransport:Close().
            end finally.
        end.

        return new Response(oParser:StatusCode, oParser:ReasonPhrase, oParser:Headers, oParser:Body).
    end method.

    method private logical WantsClose(poRequest as Request):
        define variable cConn as character no-undo.
        cConn = poRequest:Headers:Get("Connection").
        if cConn = ? then return false.
        return lookup("close", replace(lc(cConn), " ", "")) > 0.
    end method.

    method private logical IsIdempotent(pcMethod as character):
        return lookup(pcMethod, "GET,HEAD,PUT,DELETE,OPTIONS,TRACE") > 0.
    end method.

end class.
