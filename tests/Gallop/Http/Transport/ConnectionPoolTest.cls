using OpenEdge.Core.Assert.
using Gallop.Http.Support.FakeNetwork.
using Gallop.Http.Support.FakeTransport.
using Gallop.Http.Tls.TlsOptions.
using Gallop.Http.Transport.ConnectionPool.
using Gallop.Http.Transport.ISocketTransport.

block-level on error undo, throw.

class Gallop.Http.Transport.ConnectionPoolTest:

    var private FakeNetwork oNet.
    var private ConnectionPool oPool.

    @Setup.
    method public void Setup():
        oNet  = new FakeNetwork().
        oPool = new ConnectionPool(oNet).
    end method.

    @Test.
    method public void AcquireCreatesAndConnectsANewTransport():
        var FakeTransport oFake.
        var ISocketTransport oT.
        var logical lReused.
        oFake = oNet:Add().
        oT = oPool:Acquire("example.com", 8080, false, output lReused).
        Assert:IsFalse(lReused).
        Assert:Equals("example.com", oFake:Host).
        Assert:Equals(8080, oFake:Port).
        Assert:Equals(1, oFake:ConnectCount).
    end method.

    @Test.
    method public void ReleasedConnectionIsReusedForTheSameHost():
        var FakeTransport oFake.
        var ISocketTransport oT.
        var logical lReused.
        oFake = oNet:Add().
        oT = oPool:Acquire("example.com", 80, false, output lReused).
        oPool:Release("example.com", 80, false, oT, true).
        Assert:Equals(1, oPool:IdleCount).
        oT = oPool:Acquire("example.com", 80, false, output lReused).
        Assert:IsTrue(lReused).
        Assert:Equals(0, oPool:IdleCount).
        Assert:Equals(1, oFake:ConnectCount).
        Assert:Equals(1, oNet:CreatedCount).
    end method.

    @Test.
    method public void DifferentHostPortOrSchemeDoNotShareConnections():
        var ISocketTransport oT.
        var logical lReused.
        oNet:Add(). oNet:Add(). oNet:Add(). oNet:Add().
        oT = oPool:Acquire("a.com", 80, false, output lReused).
        oPool:Release("a.com", 80, false, oT, true).
        oPool:Acquire("b.com", 80, false, output lReused).
        Assert:IsFalse(lReused).
        oPool:Acquire("a.com", 81, false, output lReused).
        Assert:IsFalse(lReused).
        oPool:Acquire("a.com", 80, true, output lReused).
        Assert:IsFalse(lReused).
        oPool:Acquire("a.com", 80, false, output lReused).
        Assert:IsTrue(lReused).
    end method.

    @Test.
    method public void HostMatchIsCaseInsensitive():
        var ISocketTransport oT.
        var logical lReused.
        oNet:Add().
        oT = oPool:Acquire("Example.COM", 80, false, output lReused).
        oPool:Release("Example.COM", 80, false, oT, true).
        oPool:Acquire("example.com", 80, false, output lReused).
        Assert:IsTrue(lReused).
    end method.

    @Test.
    method public void NonReusableReleaseClosesTheTransport():
        var FakeTransport oFake.
        var ISocketTransport oT.
        var logical lReused.
        oFake = oNet:Add().
        oT = oPool:Acquire("example.com", 80, false, output lReused).
        oPool:Release("example.com", 80, false, oT, false).
        Assert:Equals(0, oPool:IdleCount).
        Assert:Equals(1, oFake:CloseCount).
    end method.

    @Test.
    method public void ExcessIdleConnectionsAreClosed():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var FakeTransport oF3.
        var ISocketTransport oT1.
        var ISocketTransport oT2.
        var ISocketTransport oT3.
        var logical lR.
        oPool:MaxIdlePerHost = 2.
        oF1 = oNet:Add(). oF2 = oNet:Add(). oF3 = oNet:Add().
        oT1 = oPool:Acquire("h", 80, false, output lR).
        oT2 = oPool:Acquire("h", 80, false, output lR).
        oT3 = oPool:Acquire("h", 80, false, output lR).
        oPool:Release("h", 80, false, oT1, true).
        oPool:Release("h", 80, false, oT2, true).
        oPool:Release("h", 80, false, oT3, true).
        Assert:Equals(2, oPool:IdleCount).
        /* the oldest idle connection is the one dropped */
        Assert:Equals(1, oF1:CloseCount).
        Assert:Equals(0, oF2:CloseCount).
        Assert:Equals(0, oF3:CloseCount).
    end method.

    @Test.
    method public void ExpiredIdleConnectionIsClosedNotReused():
        var FakeTransport oFake.
        var ISocketTransport oT.
        var logical lReused.
        oPool:IdleTimeoutMs = 0.      /* everything is instantly stale */
        oFake = oNet:Add().
        oNet:Add().
        oT = oPool:Acquire("h", 80, false, output lReused).
        oPool:Release("h", 80, false, oT, true).
        oT = oPool:Acquire("h", 80, false, output lReused).
        Assert:IsFalse(lReused).
        Assert:Equals(1, oFake:CloseCount).
        Assert:Equals(2, oNet:CreatedCount).
    end method.

    @Test.
    method public void CloseAllClosesEveryIdleConnection():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var ISocketTransport oT1.
        var ISocketTransport oT2.
        var logical lR.
        oF1 = oNet:Add(). oF2 = oNet:Add().
        oT1 = oPool:Acquire("a", 80, false, output lR).
        oT2 = oPool:Acquire("b", 80, false, output lR).
        oPool:Release("a", 80, false, oT1, true).
        oPool:Release("b", 80, false, oT2, true).
        oPool:CloseAll().
        Assert:Equals(0, oPool:IdleCount).
        Assert:Equals(1, oF1:CloseCount).
        Assert:Equals(1, oF2:CloseCount).
    end method.

    @Test.
    method public void MostRecentlyUsedConnectionIsHandedOutFirst():
        var FakeTransport oF1.
        var FakeTransport oF2.
        var ISocketTransport oT1.
        var ISocketTransport oT2.
        var ISocketTransport oT.
        var logical lR.
        oF1 = oNet:Add(). oF2 = oNet:Add().
        oT1 = oPool:Acquire("h", 80, false, output lR).
        oT2 = oPool:Acquire("h", 80, false, output lR).
        oPool:Release("h", 80, false, oT1, true).
        oPool:Release("h", 80, false, oT2, true).
        oT = oPool:Acquire("h", 80, false, output lR).
        Assert:IsTrue(lR).
        Assert:IsTrue(oT = oT2).
    end method.

    @Test.
    method public void PoolPassesTlsOptionsAndConnectTimeoutToNewTransports():
        var FakeTransport oFake.
        var TlsOptions oTls.
        var ISocketTransport oT.
        var logical lReused.
        oFake = oNet:Add().
        oTls = new TlsOptions().
        oPool:Tls = oTls.
        oPool:ConnectTimeoutMs = 1500.
        oT = oPool:Acquire("example.com", 443, true, output lReused).
        Assert:IsTrue(oFake:ConfiguredTls = oTls).
        Assert:Equals(1500, oFake:ConfiguredConnectTimeoutMs).
    end method.

    @Test.
    method public void SecureConnectionsAreNotSharedAcrossDifferentTlsSettings():
        var FakeTransport oA.
        var FakeTransport oB.
        var ISocketTransport oT.
        var TlsOptions oTls.
        var logical lReused.
        oA = oNet:Add().
        oB = oNet:Add().
        oT = oPool:Acquire("example.com", 443, true, output lReused).
        oPool:Release("example.com", 443, true, oT, true).
        oTls = new TlsOptions().
        oTls:VerifyHost = false.
        oPool:Tls = oTls.
        oT = oPool:Acquire("example.com", 443, true, output lReused).
        Assert:IsFalse(lReused).         /* the verifying connection must not serve a non-verifying client */
        Assert:IsTrue(oT = cast(oB, ISocketTransport)).
    end method.

end class.
