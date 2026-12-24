/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.
using Gallop.Http.Transport.SocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.SocketTransportFactory implements ITransportFactory:

    method public ISocketTransport Create():
        return new SocketTransport().
    end method.

end class.
