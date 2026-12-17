using OpenEdge.Core.Assert.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.UrlTest:

    @Test.
    method public void ParsesFullUrl():
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse("http://example.com:8080/a/b?x=1&y=2#frag").
        Assert:Equals("http", oUrl:Scheme).
        Assert:Equals("example.com", oUrl:Host).
        Assert:Equals(8080, oUrl:Port).
        Assert:Equals("/a/b?x=1&y=2", oUrl:PathAndQuery).
    end method.

    @Test.
    method public void DefaultsPortAndPath():
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse("http://example.com").
        Assert:Equals(80, oUrl:Port).
        Assert:Equals("/", oUrl:PathAndQuery).
        Assert:IsFalse(oUrl:IsSecure).
        oUrl = Url:Parse("HTTPS://Example.COM/").
        Assert:Equals("https", oUrl:Scheme).
        Assert:Equals("example.com", oUrl:Host).
        Assert:Equals(443, oUrl:Port).
        Assert:IsTrue(oUrl:IsSecure).
    end method.

    @Test.
    method public void QueryWithoutPathGetsSlash():
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse("http://example.com?q=1").
        Assert:Equals("/?q=1", oUrl:PathAndQuery).
    end method.

    @Test.
    method public void HostHeaderOmitsDefaultPort():
        Assert:Equals("example.com", Url:Parse("http://example.com/"):HostHeader).
        Assert:Equals("example.com", Url:Parse("https://example.com:443/"):HostHeader).
        Assert:Equals("example.com:8080", Url:Parse("http://example.com:8080/"):HostHeader).
    end method.

    @Test.
    method public void ParsesIpv6Literal():
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse("http://[::1]:9000/x").
        Assert:Equals("::1", oUrl:Host).
        Assert:Equals(9000, oUrl:Port).
        Assert:Equals("[::1]:9000", oUrl:HostHeader).
    end method.

    @Test.
    method public void DropsUserInfo():
        Assert:Equals("example.com", Url:Parse("http://user:pw@example.com/"):Host).
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RejectsMissingScheme():
        Url:Parse("example.com/path").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RejectsUnsupportedScheme():
        Url:Parse("ftp://example.com/").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RejectsEmptyHost():
        Url:Parse("http:///path").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RejectsBadPort():
        Url:Parse("http://example.com:abc/").
    end method.

    @Test(expected="Gallop.Http.Errors.InvalidUrlError").
    method public void RejectsControlCharacters():
        Url:Parse("http://example.com/a" + chr(13) + chr(10) + "X: y").
    end method.

end class.
