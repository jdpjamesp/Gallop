/* Minimal absolute http/https URL. Immutable. */
using Gallop.Http.Url.
using Gallop.Http.Errors.InvalidUrlError.

block-level on error undo, throw.

class Gallop.Http.Url:

    define public property Scheme       as character no-undo get. private set.
    define public property Host         as character no-undo get. private set.
    define public property Port         as integer   no-undo get. private set.
    define public property PathAndQuery as character no-undo get. private set.

    define public property IsSecure as logical no-undo
        get():
            return Scheme = "https".
        end get.

    /* Value for the Host header: bracketed IPv6, port only when not the scheme default. */
    define public property HostHeader as character no-undo
        get():
            define variable cHost as character no-undo.
            cHost = (if index(Host, ":") > 0 then "[" + Host + "]" else Host).
            if Port <> (if IsSecure then 443 else 80) then
                cHost = cHost + ":" + string(Port).
            return cHost.
        end get.

    /* A copy with an already-encoded name=value pair appended to the query string. */
    method public Url WithQueryPair(pcEncodedPair as character):
        return new Url(Scheme, Host, Port, PathAndQuery + (if index(PathAndQuery, "?") > 0 then "&" else "?") + pcEncodedPair).
    end method.

    constructor private Url(pcScheme as character, pcHost as character, piPort as integer,
                            pcPathAndQuery as character):
        assign Scheme       = pcScheme
               Host         = pcHost
               Port         = piPort
               PathAndQuery = pcPathAndQuery.
    end constructor.

    /* Same scheme, host and port (the browser notion of origin). */
    method public logical IsSameOrigin(poOther as Url):
        return Scheme = poOther:Scheme and Host = poOther:Host and Port = poOther:Port.
    end method.

    /* Resolve a reference (a redirect Location, say) against this URL, per RFC 3986 section 5. */
    method public Url Resolve(pcRef as character):
        define variable cRef      as character no-undo.
        define variable iHash     as integer   no-undo.
        define variable cBasePath as character no-undo.
        define variable cPathQ    as character no-undo.
        define variable iQ        as integer   no-undo.
        define variable iFirst    as integer   no-undo.
        define variable iColon    as integer   no-undo.
        define variable i         as integer   no-undo.

        cRef = trim(pcRef).
        /* a Location comes from the server: no control characters (they would split the follow-up request line) */
        do i = 1 to length(cRef):
            if asc(substring(cRef, i, 1)) < 32 or asc(substring(cRef, i, 1)) = 127 then
                undo, throw new InvalidUrlError("Redirect target contains control characters").
        end.
        iHash = index(cRef, "#").
        if iHash > 0 then cRef = substring(cRef, 1, iHash - 1).
        cRef = replace(cRef, " ", "%20").
        if cRef = "" then return new Url(Scheme, Host, Port, PathAndQuery).

        /* absolute: "scheme://..." where no "/", "?" appears before the colon */
        iColon = index(cRef, "://").
        if iColon > 1 then
        do:
            iFirst = minimum(
                         (if index(cRef, "/") = 0 then 9999 else index(cRef, "/")),
                         (if index(cRef, "?") = 0 then 9999 else index(cRef, "?"))).
            if iColon < iFirst then return Gallop.Http.Url:Parse(cRef).
        end.
        if cRef begins "//" then return Gallop.Http.Url:Parse(Scheme + ":" + cRef).

        iQ = index(PathAndQuery, "?").
        cBasePath = (if iQ > 0 then substring(PathAndQuery, 1, iQ - 1) else PathAndQuery).

        if cRef begins "/" then
            cPathQ = cRef.
        else if cRef begins "?" then
            cPathQ = cBasePath + cRef.
        else
            cPathQ = substring(cBasePath, 1, r-index(cBasePath, "/")) + cRef.

        iQ = index(cPathQ, "?").
        if iQ > 0 then
            cPathQ = RemoveDotSegments(substring(cPathQ, 1, iQ - 1)) + substring(cPathQ, iQ).
        else
            cPathQ = RemoveDotSegments(cPathQ).
        return new Url(Scheme, Host, Port, cPathQ).
    end method.

    /* "/a/b/../c/./d" -> "/a/c/d" (RFC 3986 section 5.2.4) */
    method private static character RemoveDotSegments(pcPath as character):
        define variable cOut      as character no-undo.
        define variable cSeg      as character no-undo.
        define variable i         as integer   no-undo.
        define variable iCount        as integer   no-undo.
        define variable lTrailing as logical   no-undo.
        iCount = num-entries(pcPath, "/").
        do i = 2 to iCount:
            cSeg = entry(i, pcPath, "/").
            case cSeg:
                when "." then
                    lTrailing = (i = iCount).
                when ".." then
                do:
                    cOut = substring(cOut, 1, max(r-index(cOut, "/") - 1, 0)).
                    lTrailing = (i = iCount).
                end.
                otherwise
                    cOut = cOut + "/" + cSeg.
            end case.
        end.
        if cOut = "" then return "/".
        return cOut + (if lTrailing then "/" else "").
    end method.

    method public static Url Parse(pcUrl as character):
        define variable i          as integer   no-undo.
        define variable iSch       as integer   no-undo.
        define variable cScheme    as character no-undo.
        define variable cRest      as character no-undo.
        define variable iEnd       as integer   no-undo.
        define variable cAuthority as character no-undo.
        define variable cPath      as character no-undo.
        define variable iAt        as integer   no-undo.
        define variable iBr        as integer   no-undo.
        define variable iColon     as integer   no-undo.
        define variable cHost      as character no-undo.
        define variable cPort      as character no-undo.
        define variable iPort      as integer   no-undo.
        define variable iHash      as integer   no-undo.

        if pcUrl = ? or pcUrl = "" then
            undo, throw new InvalidUrlError("URL is empty").
        do i = 1 to length(pcUrl):
            if asc(substring(pcUrl, i, 1)) <= 32 or asc(substring(pcUrl, i, 1)) = 127 then
                undo, throw new InvalidUrlError("URL contains whitespace or control characters").
        end.

        iSch = index(pcUrl, "://").
        if iSch < 2 then
            undo, throw new InvalidUrlError(substitute("URL has no scheme: &1", pcUrl)).
        cScheme = lc(substring(pcUrl, 1, iSch - 1)).
        if cScheme <> "http" and cScheme <> "https" then
            undo, throw new InvalidUrlError(substitute("Unsupported scheme: &1", cScheme)).

        cRest = substring(pcUrl, iSch + 3).
        iHash = index(cRest, "#").
        if iHash > 0 then cRest = substring(cRest, 1, iHash - 1).

        iEnd = length(cRest) + 1.
        do i = 1 to length(cRest):
            if index("/?", substring(cRest, i, 1)) > 0 then
            do:
                iEnd = i.
                leave.
            end.
        end.
        cAuthority = substring(cRest, 1, iEnd - 1).
        cPath      = substring(cRest, iEnd).
        if cPath = "" then cPath = "/".
        else if cPath begins "?" then cPath = "/" + cPath.

        /* drop user:password@ */
        iAt = r-index(cAuthority, "@").
        if iAt > 0 then cAuthority = substring(cAuthority, iAt + 1).

        cPort = "".
        if cAuthority begins "[" then
        do:
            iBr = index(cAuthority, "]").
            if iBr = 0 then
                undo, throw new InvalidUrlError("Unterminated IPv6 literal").
            cHost = substring(cAuthority, 2, iBr - 2).
            if length(cAuthority) > iBr then
            do:
                if substring(cAuthority, iBr + 1, 1) <> ":" then
                    undo, throw new InvalidUrlError("Unexpected text after IPv6 literal").
                cPort = substring(cAuthority, iBr + 2).
                if cPort = "" then cPort = ?.
            end.
        end.
        else
        do:
            iColon = r-index(cAuthority, ":").
            if iColon > 0 then
                assign cHost = substring(cAuthority, 1, iColon - 1)
                       cPort = substring(cAuthority, iColon + 1).
            else
                cHost = cAuthority.
        end.

        if cHost = "" then
            undo, throw new InvalidUrlError("URL has no host").

        if cPort = ? or (cPort <> "" and (trim(cPort, "0123456789") <> "" or length(cPort) > 5)) then
            undo, throw new InvalidUrlError(substitute("Invalid port in URL: &1", pcUrl)).
        if cPort = "" then
            iPort = (if cScheme = "https" then 443 else 80).
        else
        do:
            iPort = integer(cPort).
            if iPort < 1 or iPort > 65535 then
                undo, throw new InvalidUrlError(substitute("Port out of range: &1", cPort)).
        end.

        return new Url(cScheme, lc(cHost), iPort, cPath).
    end method.

end class.
