using OpenEdge.Core.Assert.
using Gallop.Http.Tls.TlsOptions.
using Gallop.Http.Transport.SocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.SocketTransportTest:

    @Test.
    method public void PlainConnectStringHasHostPortAndConnectTimeout():
        Assert:Equals("-H example.com -S 80 -clientConnectTimeout 5000",
                      SocketTransport:ConnectString("example.com", 80, false, ?, 5000)).
    end method.

    @Test.
    method public void NoConnectTimeoutOmitsTheOption():
        Assert:Equals("-H example.com -S 80", SocketTransport:ConnectString("example.com", 80, false, ?, 0)).
    end method.

    @Test.
    method public void SecureConnectStringAddsTlsOptionsAndSni():
        Assert:Equals("-H example.com -S 443 -ssl -servername example.com",
                      SocketTransport:ConnectString("example.com", 443, true, new TlsOptions(), 0)).
    end method.

    @Test.
    method public void SecureWithoutExplicitOptionsStillVerifiesAndSendsSni():
        define variable cStr as character no-undo.
        cStr = SocketTransport:ConnectString("example.com", 443, true, ?, 2000).
        Assert:IsTrue(index(cStr, "-ssl") > 0).
        Assert:IsTrue(index(cStr, "-servername example.com") > 0).
        Assert:IsFalse(index(cStr, "-nohostverify") > 0).
        Assert:IsTrue(index(cStr, "-clientConnectTimeout 2000") > 0).
    end method.

end class.
