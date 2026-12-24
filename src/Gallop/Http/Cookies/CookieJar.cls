/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* In-memory cookie store following the practical core of RFC 6265: host-only vs Domain cookies,
   Path matching, Secure, Max-Age/Expires, replacement by (name, domain, path), a size cap.
   No public-suffix list: single-label Domain values (e.g. "com") are rejected, nothing smarter. */
using Gallop.Http.HeaderCollection.
using Gallop.Http.Url.

block-level on error undo, throw.

class Gallop.Http.Cookies.CookieJar:

    define private temp-table ttCookie no-undo
        field seq        as integer
        field cName      as character case-sensitive
        field cValue     as character
        field cDomain    as character
        field lHostOnly  as logical
        field cPath      as character
        field lSecure    as logical
        field dtExpires  as datetime-tz
        index idxSeq is primary unique seq
        index idxKey cName cDomain cPath.

    define private variable iNextSeq as integer no-undo initial 1.

    define public property Count as integer no-undo get. private set.

    /* Oldest cookies are dropped beyond this many. */
    define public property MaxCookies as integer no-undo initial 3000
        get.
        set.

    /* Pin "now" (tests); unknown = use the clock. */
    define public property FixedNow as datetime-tz no-undo
        get.
        set.

    method public void Clear():
        empty temp-table ttCookie.
        Count = 0.
    end method.

    /* Take every Set-Cookie header of a response received from poUrl. */
    method public void Store(poUrl as Url, poHeaders as HeaderCollection):
        define variable i as integer no-undo.
        do i = 1 to poHeaders:Count:
            if lc(poHeaders:NameAt(i)) = "set-cookie" then
                StoreOne(poUrl, poHeaders:ValueAt(i)).
        end.
    end method.

    /* Value for a Cookie request header to poUrl, or ? when no cookie applies. */
    method public character HeaderFor(poUrl as Url):
        define variable cResult as character no-undo.
        cResult = ?.
        define variable cPath as character no-undo.
        define variable lIp as logical no-undo.

        PurgeExpired().
        cPath = RequestPath(poUrl).
        lIp   = IsIpAddress(poUrl:Host).
        for each ttCookie by length(ttCookie.cPath) descending by ttCookie.seq:
            if ttCookie.lSecure and not poUrl:IsSecure then next.
            if not DomainMatches(poUrl:Host, ttCookie.cDomain, ttCookie.lHostOnly, lIp) then next.
            if not PathMatches(cPath, ttCookie.cPath) then next.
            cResult = (if cResult = ? then "" else cResult + "; ") + ttCookie.cName + "=" + ttCookie.cValue.
        end.
        return cResult.
    end method.

    /* ---- storing ---- */

    method private void StoreOne(poUrl as Url, pcLine as character):
        define variable cPair as character no-undo.
        define variable cAttr as character no-undo.
        define variable cAttrName as character no-undo.
        define variable cAttrVal as character no-undo.
        define variable iEq as integer no-undo.
        define variable i as integer no-undo.
        define variable cName as character no-undo.
        define variable cValue as character no-undo.
        define variable cDomain as character no-undo.
        define variable cPath as character no-undo.
        define variable lHostOnly as logical no-undo.
        lHostOnly = true.
        define variable lSecure as logical no-undo.
        define variable dtExpires as datetime-tz no-undo.
        dtExpires = ?.
        define variable dtMaxAge as datetime-tz no-undo.
        dtMaxAge = ?.
        define variable lMaxAge as logical no-undo.
        define variable dtParsed as datetime-tz no-undo.
        define variable iSecs as int64 no-undo.

        cPair = trim(entry(1, pcLine, ";")).
        iEq = index(cPair, "=").
        if iEq < 2 then return.
        assign cName  = trim(substring(cPair, 1, iEq - 1))
               cValue = trim(substring(cPair, iEq + 1)).
        if not ValidName(cName) then return.

        cDomain = lc(poUrl:Host).
        cPath   = DefaultPath(poUrl).

        do i = 2 to num-entries(pcLine, ";"):
            cAttr = trim(entry(i, pcLine, ";")).
            iEq = index(cAttr, "=").
            if iEq > 0 then
                assign cAttrName = lc(trim(substring(cAttr, 1, iEq - 1)))
                       cAttrVal  = trim(substring(cAttr, iEq + 1)).
            else
                assign cAttrName = lc(cAttr)
                       cAttrVal  = "".

            case cAttrName:
                when "domain" then
                do:
                    cAttrVal = lc(left-trim(cAttrVal, ".")).
                    if cAttrVal <> "" and not IsIpAddress(poUrl:Host) then
                    do:
                        /* must cover the request host and be more than a bare TLD */
                        if index(cAttrVal, ".") = 0 then return.
                        if not HostCoveredBy(poUrl:Host, cAttrVal) then return.
                        assign cDomain   = cAttrVal
                               lHostOnly = false.
                    end.
                end.
                when "path" then
                    if cAttrVal begins "/" then cPath = cAttrVal.
                when "secure" then
                    lSecure = true.
                when "max-age" then
                do:
                    if IsDigits(cAttrVal) then
                        assign lMaxAge  = true
                               iSecs    = minimum(int64(cAttrVal), 315360000)   /* cap at 10 years */
                               dtMaxAge = add-interval(CurrentTime(), iSecs, "seconds").
                    else if cAttrVal begins "-" and IsDigits(substring(cAttrVal, 2)) then
                        assign lMaxAge  = true       /* zero or negative: expire at once */
                               dtMaxAge = add-interval(CurrentTime(), -1, "seconds").
                end.
                when "expires" then
                do:
                    dtParsed = ParseDate(cAttrVal).
                    if dtParsed <> ? then dtExpires = dtParsed.
                end.
            end case.
        end.

        if lSecure and not poUrl:IsSecure then return.      /* an insecure origin may not set Secure cookies */
        if lMaxAge then dtExpires = dtMaxAge.               /* Max-Age wins over Expires */

        find first ttCookie where ttCookie.cName = cName and ttCookie.cDomain = cDomain
                              and ttCookie.cPath = cPath no-error.

        if dtExpires <> ? and dtExpires <= CurrentTime() then
        do:
            /* already expired: that is how a server deletes a cookie */
            if available ttCookie then
            do:
                delete ttCookie.
                Count = Count - 1.
            end.
            return.
        end.

        if not available ttCookie then
        do:
            create ttCookie.
            assign ttCookie.seq     = iNextSeq
                   ttCookie.cName   = cName
                   ttCookie.cDomain = cDomain
                   ttCookie.cPath   = cPath
                   iNextSeq         = iNextSeq + 1
                   Count            = Count + 1.
        end.
        assign ttCookie.cValue    = cValue
               ttCookie.lHostOnly = lHostOnly
               ttCookie.lSecure   = lSecure
               ttCookie.dtExpires = dtExpires.

        do while Count > MaxCookies:
            find first ttCookie.
            delete ttCookie.
            Count = Count - 1.
        end.
    end method.

    method private void PurgeExpired():
        define variable dtNow as datetime-tz no-undo.
        dtNow = CurrentTime().
        for each ttCookie where ttCookie.dtExpires <> ?:
            if ttCookie.dtExpires <= dtNow then
            do:
                delete ttCookie.
                Count = Count - 1.
            end.
        end.
    end method.

    /* ---- matching helpers ---- */

    method private datetime-tz CurrentTime():
        return (if FixedNow <> ? then FixedNow else now).
    end method.

    method private logical ValidName(pcName as character):
        define variable i as integer no-undo.
        if pcName = "" then return false.
        do i = 1 to length(pcName):
            if asc(substring(pcName, i, 1)) <= 32 or asc(substring(pcName, i, 1)) = 127
               or index(";,=", substring(pcName, i, 1)) > 0 then return false.
        end.
        return true.
    end method.

    method private logical IsDigits(pcValue as character):
        return pcValue <> "" and length(pcValue) <= 18 and trim(pcValue, "0123456789") = "".
    end method.

    method private logical IsIpAddress(pcHost as character):
        if index(pcHost, ":") > 0 then return true.                      /* IPv6 */
        return trim(pcHost, "0123456789.") = "" and index(pcHost, ".") > 0.   /* IPv4 */
    end method.

    method private logical DomainMatches(pcHost as character, pcDomain as character,
                                         plHostOnly as logical, plHostIsIp as logical):
        if pcHost = pcDomain then return true.
        if plHostOnly or plHostIsIp then return false.
        return HostCoveredBy(pcHost, pcDomain).
    end method.

    /* host is the domain itself or a subdomain of it. (Not MATCHES: there "." is a wildcard, which would
       let "badexample.com" pass for "example.com".) */
    method private logical HostCoveredBy(pcHost as character, pcDomain as character):
        define variable cSuffix as character no-undo.
        if pcHost = pcDomain then return true.
        cSuffix = "." + pcDomain.
        return length(pcHost) > length(cSuffix)
               and substring(pcHost, length(pcHost) - length(cSuffix) + 1) = cSuffix.
    end method.

    method private character RequestPath(poUrl as Url):
        define variable iQ as integer no-undo.
        iQ = index(poUrl:PathAndQuery, "?").
        return (if iQ > 0 then substring(poUrl:PathAndQuery, 1, iQ - 1) else poUrl:PathAndQuery).
    end method.

    /* RFC 6265 5.1.4: the directory part of the request path, without its trailing slash. */
    method private character DefaultPath(poUrl as Url):
        define variable cPath as character no-undo.
        define variable iLast as integer no-undo.
        cPath = RequestPath(poUrl).
        iLast = r-index(cPath, "/").
        if not cPath begins "/" or iLast <= 1 then return "/".
        return substring(cPath, 1, iLast - 1).
    end method.

    method private logical PathMatches(pcRequestPath as character, pcCookiePath as character):
        if pcRequestPath = pcCookiePath then return true.
        if not pcRequestPath begins pcCookiePath then return false.
        return pcCookiePath matches "*/" or substring(pcRequestPath, length(pcCookiePath) + 1, 1) = "/".
    end method.

    /* Lenient cookie date: "Wed, 01 Jan 2031 00:00:00 GMT", "Sunday, 06-Nov-94 08:49:37 GMT", ... */
    method private datetime-tz ParseDate(pcDate as character):
        define variable cNorm as character no-undo.
        define variable cTok as character no-undo.
        define variable i as integer no-undo.
        define variable iDay as integer no-undo.
        iDay = ?.
        define variable iMonth as integer no-undo.
        iMonth = ?.
        define variable iYear as integer no-undo.
        iYear = ?.
        define variable iHour as integer no-undo.
        iHour = ?.
        define variable iMin as integer no-undo.
        define variable iSec as integer no-undo.
        define variable iM as integer no-undo.

        cNorm = replace(replace(replace(pcDate, ",", " "), "-", " "), "  ", " ").
        do i = 1 to num-entries(cNorm, " "):
            cTok = trim(entry(i, cNorm, " ")).
            if cTok = "" then next.
            if num-entries(cTok, ":") = 3 and iHour = ? then
            do:
                if IsDigits(entry(1, cTok, ":")) and IsDigits(entry(2, cTok, ":")) and IsDigits(entry(3, cTok, ":")) then
                    assign iHour = integer(entry(1, cTok, ":"))
                           iMin  = integer(entry(2, cTok, ":"))
                           iSec  = integer(entry(3, cTok, ":")).
            end.
            else if IsDigits(cTok) and length(cTok) <= 2 and iDay = ? then
                iDay = integer(cTok).
            else if IsDigits(cTok) and length(cTok) >= 2 and length(cTok) <= 4 and iYear = ? then
                iYear = integer(cTok).
            else if length(cTok) >= 3 and iMonth = ? then
            do:
                iM = lookup(lc(substring(cTok, 1, 3)), "jan,feb,mar,apr,may,jun,jul,aug,sep,oct,nov,dec").
                if iM > 0 then iMonth = iM.
            end.
        end.
        if iDay = ? or iMonth = ? or iYear = ? or iHour = ? then return ?.
        if iYear < 70 then iYear = iYear + 2000.
        else if iYear < 100 then iYear = iYear + 1900.
        if iDay < 1 or iDay > 31 or iHour > 23 or iMin > 59 or iSec > 59 then return ?.
        return datetime-tz(iMonth, iDay, iYear, iHour, iMin, iSec, 0, 0).
        catch e as Progress.Lang.Error:
            return ?.      /* e.g. 31 Feb */
        end catch.
    end method.

end class.
