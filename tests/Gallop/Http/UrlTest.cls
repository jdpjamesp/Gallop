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
    method public void ResolveRejectsControlCharactersInAReference():
        Url:Parse("http://example.com/a"):Resolve("/x" + chr(13) + chr(10) + "X-Injected: 1").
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

    method private character Resolved(pcBase as character, pcRef as character):
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse(pcBase):Resolve(pcRef).
        return oUrl:Scheme + "://" + oUrl:HostHeader + oUrl:PathAndQuery.
    end method.

    @Test.
    method public void ResolvesAbsoluteReference():
        Assert:Equals("https://other.org/x", Resolved("http://a.com/p/q", "https://other.org/x")).
    end method.

    @Test.
    method public void ResolvesSchemeRelativeReference():
        Assert:Equals("https://other.org/x?y=1", Resolved("https://a.com/p", "//other.org/x?y=1")).
    end method.

    @Test.
    method public void ResolvesAbsolutePathReference():
        Assert:Equals("http://a.com:8080/new?z=2", Resolved("http://a.com:8080/p/q?old=1", "/new?z=2")).
    end method.

    @Test.
    method public void ResolvesRelativePathAgainstTheBaseDirectory():
        Assert:Equals("http://a.com/p/next", Resolved("http://a.com/p/q", "next")).
        Assert:Equals("http://a.com/next", Resolved("http://a.com/q", "next")).
        Assert:Equals("http://a.com/next", Resolved("http://a.com", "next")).
        Assert:Equals("http://a.com/p/q/r", Resolved("http://a.com/p/q/", "r")).
    end method.

    @Test.
    method public void ResolvesDotSegments():
        Assert:Equals("http://a.com/b/x", Resolved("http://a.com/b/c/d", "../x")).
        Assert:Equals("http://a.com/x", Resolved("http://a.com/b/c/d", "../../x")).
        Assert:Equals("http://a.com/x", Resolved("http://a.com/b/c/d", "../../../../x")).
        Assert:Equals("http://a.com/b/c/x", Resolved("http://a.com/b/c/d", "./x")).
        Assert:Equals("http://a.com/a/c", Resolved("http://a.com/", "/a/b/../c")).
    end method.

    @Test.
    method public void ResolvesQueryOnlyAndEmptyReferences():
        Assert:Equals("http://a.com/p/q?n=2", Resolved("http://a.com/p/q?n=1", "?n=2")).
        Assert:Equals("http://a.com/p/q?n=1", Resolved("http://a.com/p/q?n=1", "")).
        Assert:Equals("http://a.com/p/q?n=1", Resolved("http://a.com/p/q?n=1", "#section")).
    end method.

    @Test.
    method public void ResolveEncodesSpacesSomeServersSendInLocation():
        Assert:Equals("http://a.com/my%20file", Resolved("http://a.com/", "/my file")).
    end method.

    @Test.
    method public void SameOriginComparesSchemeHostAndPort():
        define variable oUrl as Url no-undo.
        oUrl = Url:Parse("http://a.com/x").
        Assert:IsTrue(oUrl:IsSameOrigin(Url:Parse("http://A.com:80/y"))).
        Assert:IsFalse(oUrl:IsSameOrigin(Url:Parse("https://a.com/x"))).
        Assert:IsFalse(oUrl:IsSameOrigin(Url:Parse("http://a.com:81/x"))).
        Assert:IsFalse(oUrl:IsSameOrigin(Url:Parse("http://b.com/x"))).
    end method.

end class.
