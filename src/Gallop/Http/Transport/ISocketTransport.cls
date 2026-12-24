/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* The seam between the HTTP logic and the network. Production code uses SocketTransport;
   unit tests use an in-memory fake so parsing, redirects, pooling etc. need no sockets. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Tls.TlsOptions.

interface Gallop.Http.Transport.ISocketTransport:

    /* Called before Connect: TLS settings (may be unknown) and the longest a connect may take in
       milliseconds (0 = the OpenEdge default). */
    method public void Configure(poTls as TlsOptions, piConnectTimeoutMs as integer).

    method public void Connect(pcHost as character, piPort as integer, plSecure as logical).

    /* Send every byte of poData (blocks until written). */
    method public void Write(poData as ByteBuffer).

    /* Longest a Read may wait for data, in whole seconds; 0 = wait forever. A Read that waits
       longer raises Gallop.Http.Errors.TimeoutError. */
    method public void SetReadTimeout(piSeconds as integer).

    /* Read whatever is available (blocking) into pmBuffer, at most piMaxBytes.
       Returns the byte count; 0 means the peer closed the connection. */
    method public int64 Read(pmBuffer as memptr, piMaxBytes as int64).

    method public void Close().

end interface.
