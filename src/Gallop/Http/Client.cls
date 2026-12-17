/* Synchronous HTTP client. One connection per request for now (keep-alive arrives in phase 2). */
using Gallop.Http.Request.
using Gallop.Http.Response.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.
using Gallop.Http.Transport.SocketTransportFactory.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Http.Wire.ResponseParser.

block-level on error undo, throw.

class Gallop.Http.Client:

    define private variable oFactory as ITransportFactory no-undo.

    /* Bytes requested per socket read. */
    define public property ReadBufferSize as integer no-undo initial 65536
        get.
        set.

    constructor public Client():
        oFactory = new SocketTransportFactory().
    end constructor.

    constructor public Client(poFactory as ITransportFactory):
        oFactory = poFactory.
    end constructor.

    method public Response Execute(poRequest as Request):
        define variable oTransport as ISocketTransport no-undo.
        define variable oParser    as ResponseParser   no-undo.
        define variable mBuf       as memptr           no-undo.
        define variable iRead      as int64            no-undo.

        oTransport = oFactory:Create().

        /* Whatever happens below, the buffer is freed and the transport closed. */
        do on error undo, throw:
            oParser = new ResponseParser(poRequest:Method = "HEAD").
            set-size(mBuf) = ReadBufferSize.
            oTransport:Connect(poRequest:Url:Host, poRequest:Url:Port, poRequest:Url:IsSecure).
            oTransport:Write(RequestWriter:Write(poRequest)).
            do while not oParser:IsComplete:
                iRead = oTransport:Read(mBuf, ReadBufferSize).
                if iRead = 0 then
                    oParser:Finish().
                else
                    oParser:Feed(mBuf, iRead).
            end.
            finally:
                set-size(mBuf) = 0.
                oTransport:Close().
            end finally.
        end.

        return new Response(oParser:StatusCode, oParser:ReasonPhrase, oParser:Headers, oParser:Body).
    end method.

end class.
