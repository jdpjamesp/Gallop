using OpenEdge.Core.Assert.
using Gallop.Http.ProxyOptions.

block-level on error undo, throw.

class Gallop.Http.ProxyOptionsTest:

    @Test.
    method public void ParsesHostAndPortFromAUrl():
        define variable oP as ProxyOptions no-undo.
        oP = ProxyOptions:Parse("http://proxy.corp:3128").
        Assert:Equals("proxy.corp", oP:Host).
        Assert:Equals(3128, oP:Port).
    end method.

    @Test.
    method public void DefaultPortIs8080WhenOmitted():
        Assert:Equals(8080, ProxyOptions:Parse("http://proxy.corp"):Port).
    end method.

    @Test.
    method public void CredentialsInTheUrlArePercentDecoded():
        define variable oP as ProxyOptions no-undo.
        oP = ProxyOptions:Parse("http://us%40er:p%3Ass@proxy:80").
        Assert:Equals("us@er", oP:UserName).
        Assert:Equals("p:ss", oP:Password).
        Assert:Equals("proxy", oP:Host).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void HttpsProxiesAreRejectedBecauseOpenEdgeCannotSpeakTlsToThemAndTunnel():
        ProxyOptions:Parse("https://proxy:443").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void NonNumericProxyPortIsAnInvalidUrlNotARuntimeError():
        ProxyOptions:Parse("http://proxy:abc").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void OutOfRangeProxyPortIsRejected():
        ProxyOptions:Parse("http://proxy:70000").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void BadPercentEscapeInProxyCredentialsIsRejected():
        ProxyOptions:Parse("http://u:p%zz@proxy:8080").
    end method.

    @Test.
    method public void BracketedIpv6ProxyHostIsParsed():
        define variable oP as ProxyOptions no-undo.
        oP = ProxyOptions:Parse("http://[::1]:3128").
        Assert:Equals("::1", oP:Host).
        Assert:Equals(3128, oP:Port).
    end method.

    @Test.
    method public void AuthorizationHeaderIsBasicWhenCredentialsExist():
        define variable oP as ProxyOptions no-undo.
        oP = new ProxyOptions("p", 1).
        Assert:IsNull(oP:AuthorizationHeader()).
        oP:UserName = "Aladdin".
        oP:Password = "open sesame".
        Assert:Equals("Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==", oP:AuthorizationHeader()).
    end method.

    @Test.
    method public void NoProxyMatchesExactHostsDomainSuffixesAndStar():
        define variable oP as ProxyOptions no-undo.
        oP = new ProxyOptions("p", 1).
        Assert:IsTrue(oP:AppliesTo("anything.com")).
        oP:NoProxy = "localhost, .internal.corp,10.0.0.5".
        Assert:IsFalse(oP:AppliesTo("localhost")).
        Assert:IsFalse(oP:AppliesTo("LOCALHOST")).
        Assert:IsFalse(oP:AppliesTo("db.internal.corp")).
        Assert:IsFalse(oP:AppliesTo("10.0.0.5")).
        Assert:IsTrue(oP:AppliesTo("internal.corp.evil.com")).
        Assert:IsTrue(oP:AppliesTo("notlocalhost")).
        oP:NoProxy = "*".
        Assert:IsFalse(oP:AppliesTo("example.com")).
    end method.

end class.
