/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
using Gallop.Http.Transport.ISocketTransport.

interface Gallop.Http.Transport.ITransportFactory:

    method public ISocketTransport Create().

end interface.
