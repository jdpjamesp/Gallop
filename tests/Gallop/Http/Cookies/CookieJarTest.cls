using OpenEdge.Core.Assert.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Url.
using Gallop.Http.Cookies.CookieJar.

block-level on error undo, throw.

class Gallop.Http.Cookies.CookieJarTest:

    define private variable oJar as CookieJar no-undo.

    @Setup.
    method public void Setup():
        oJar = new CookieJar().
        oJar:FixedNow = datetime-tz(1, 1, 2030, 12, 0, 0, 0, 0).     /* 2030-01-01 12:00 UTC */
    end method.

    /* store each Set-Cookie value as a separate response header */
    method private void Receive(pcUrl as character, pcSetCookie as character):
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Add("Set-Cookie", pcSetCookie).
        oJar:Store(Url:Parse(pcUrl), oHeaders).
    end method.

    method private character Sent(pcUrl as character):
        return oJar:HeaderFor(Url:Parse(pcUrl)).
    end method.

    @Test.
    method public void StoresAndReturnsASimpleCookie():
        Receive("http://example.com/", "sid=abc123").
        Assert:Equals("sid=abc123", Sent("http://example.com/")).
        Assert:Equals("sid=abc123", Sent("http://example.com/any/path")).
        Assert:Equals(1, oJar:Count).
    end method.

    @Test.
    method public void NothingIsSentWhenTheJarHasNoMatch():
        Assert:IsNull(Sent("http://example.com/")).
        Receive("http://example.com/", "a=1").
        Assert:IsNull(Sent("http://other.com/")).
    end method.

    @Test.
    method public void CookieWithoutDomainIsHostOnly():
        Receive("http://example.com/", "a=1").
        Assert:IsNull(Sent("http://sub.example.com/")).
        Assert:Equals("a=1", Sent("http://EXAMPLE.com/")).
    end method.

    @Test.
    method public void DomainAttributeAllowsSubdomains():
        Receive("http://www.example.com/", "a=1; Domain=example.com").
        Assert:Equals("a=1", Sent("http://example.com/")).
        Assert:Equals("a=1", Sent("http://api.example.com/")).
        Assert:IsNull(Sent("http://badexample.com/")).
    end method.

    @Test.
    method public void LeadingDotInDomainIsIgnored():
        Receive("http://www.example.com/", "a=1; Domain=.example.com").
        Assert:Equals("a=1", Sent("http://example.com/")).
    end method.

    @Test.
    method public void DomainThatDoesNotCoverTheRequestHostIsRejected():
        Receive("http://example.com/", "a=1; Domain=other.com").
        Receive("http://example.com/", "b=1; Domain=sub.example.com").
        Assert:Equals(0, oJar:Count).
    end method.

    @Test.
    method public void SingleLabelDomainsLikeComAreRejected():
        Receive("http://example.com/", "a=1; Domain=com").
        Assert:Equals(0, oJar:Count).
    end method.

    @Test.
    method public void DomainAttributeIsIgnoredForIpAddresses():
        Receive("http://127.0.0.1/", "a=1; Domain=0.0.1").
        Assert:Equals("a=1", Sent("http://127.0.0.1/")).
        Assert:IsNull(Sent("http://10.0.0.1/")).
    end method.

    @Test.
    method public void DefaultPathIsTheDirectoryOfTheRequestPath():
        Receive("http://example.com/a/b/page", "c=1").
        Assert:Equals("c=1", Sent("http://example.com/a/b/other")).
        Assert:Equals("c=1", Sent("http://example.com/a/b/")).
        Assert:Equals("c=1", Sent("http://example.com/a/b/deeper/x")).
        Assert:IsNull(Sent("http://example.com/a/")).
        Assert:IsNull(Sent("http://example.com/")).
    end method.

    @Test.
    method public void PathAttributeMatchesOnSegmentBoundaries():
        Receive("http://example.com/", "p=1; Path=/app").
        Assert:Equals("p=1", Sent("http://example.com/app")).
        Assert:Equals("p=1", Sent("http://example.com/app/x")).
        Assert:IsNull(Sent("http://example.com/application")).
        Assert:IsNull(Sent("http://example.com/")).
    end method.

    @Test.
    method public void SecureCookiesAreOnlySentOverHttps():
        Receive("https://example.com/", "s=1; Secure").
        Assert:Equals("s=1", Sent("https://example.com/")).
        Assert:IsNull(Sent("http://example.com/")).
    end method.

    @Test.
    method public void SecureCookieFromPlainHttpIsRejected():
        Receive("http://example.com/", "s=1; Secure").
        Assert:Equals(0, oJar:Count).
    end method.

    @Test.
    method public void MaxAgeExpiresTheCookie():
        Receive("http://example.com/", "a=1; Max-Age=60").
        Assert:Equals("a=1", Sent("http://example.com/")).
        oJar:FixedNow = datetime-tz(1, 1, 2030, 12, 2, 0, 0, 0).
        Assert:IsNull(Sent("http://example.com/")).
        Assert:Equals(0, oJar:Count).        /* expired cookies are purged on use */
    end method.

    @Test.
    method public void MaxAgeZeroOrNegativeDeletesAnExistingCookie():
        Receive("http://example.com/", "a=1").
        Receive("http://example.com/", "a=1; Max-Age=0").
        Assert:Equals(0, oJar:Count).
        Receive("http://example.com/", "b=1").
        Receive("http://example.com/", "b=1; Max-Age=-5").
        Assert:Equals(0, oJar:Count).
    end method.

    @Test.
    method public void ExpiresDateIsHonoured():
        Receive("http://example.com/", "future=1; Expires=Wed, 01 Jan 2031 00:00:00 GMT").
        Receive("http://example.com/", "past=1; Expires=Mon, 01 Jan 2029 00:00:00 GMT").
        Assert:Equals("future=1", Sent("http://example.com/")).
        Assert:Equals(1, oJar:Count).
    end method.

    @Test.
    method public void ExpiresInOldAndTwoDigitYearFormatsParses():
        Receive("http://example.com/", "old=1; Expires=Sunday, 06-Nov-94 08:49:37 GMT").
        Assert:Equals(0, oJar:Count).                 /* 1994: already expired */
        Receive("http://example.com/", "new=1; Expires=Tue, 02-Jan-45 00:00:00 GMT").
        Assert:Equals("new=1", Sent("http://example.com/")).   /* 2045 */
    end method.

    @Test.
    method public void MaxAgeTakesPrecedenceOverExpires():
        Receive("http://example.com/", "a=1; Expires=Mon, 01 Jan 2029 00:00:00 GMT; Max-Age=3600").
        Assert:Equals("a=1", Sent("http://example.com/")).
    end method.

    @Test.
    method public void SameNameDomainAndPathReplacesTheOldValue():
        Receive("http://example.com/", "a=1").
        Receive("http://example.com/", "a=2").
        Assert:Equals(1, oJar:Count).
        Assert:Equals("a=2", Sent("http://example.com/")).
    end method.

    @Test.
    method public void SameNameOnDifferentPathsAreDistinctAndLongerPathsComeFirst():
        Receive("http://example.com/", "a=root; Path=/").
        Receive("http://example.com/", "a=deep; Path=/x/y").
        Assert:Equals(2, oJar:Count).
        Assert:Equals("a=deep; a=root", Sent("http://example.com/x/y/z")).
    end method.

    @Test.
    method public void MultipleCookiesAreJoinedWithSemicolons():
        define variable oHeaders as HeaderCollection no-undo.
        oHeaders = new HeaderCollection().
        oHeaders:Add("Set-Cookie", "a=1").
        oHeaders:Add("Set-Cookie", "b=2; Expires=Wed, 01 Jan 2031 00:00:00 GMT").   /* comma inside the date */
        oHeaders:Add("Set-Cookie", "c=3; HttpOnly; SameSite=Lax").
        oJar:Store(Url:Parse("http://example.com/"), oHeaders).
        Assert:Equals(3, oJar:Count).
        Assert:Equals("a=1; b=2; c=3", Sent("http://example.com/")).
    end method.

    @Test.
    method public void ValuesMayContainEqualsSignsAndSurroundingSpacesAreTrimmed():
        Receive("http://example.com/", "  token = a=b==  ;  Path = /").
        Assert:Equals("token=a=b==", Sent("http://example.com/")).
    end method.

    @Test.
    method public void MalformedSetCookieValuesAreIgnored():
        Receive("http://example.com/", "novalue").
        Receive("http://example.com/", "=nameless").
        Receive("http://example.com/", "").
        Receive("http://example.com/", "bad name=1").
        Assert:Equals(0, oJar:Count).
    end method.

    @Test.
    method public void CookiesOverTheCapEvictTheOldest():
        define variable i as integer no-undo.
        oJar:MaxCookies = 5.
        do i = 1 to 8:
            Receive("http://example.com/", "c" + string(i) + "=v").
        end.
        Assert:Equals(5, oJar:Count).
        Assert:IsFalse(index(Sent("http://example.com/"), "c1=") > 0).
        Assert:IsTrue(index(Sent("http://example.com/"), "c8=v") > 0).
    end method.

    @Test.
    method public void ClearEmptiesTheJar():
        Receive("http://example.com/", "a=1").
        oJar:Clear().
        Assert:Equals(0, oJar:Count).
        Assert:IsNull(Sent("http://example.com/")).
    end method.

end class.
