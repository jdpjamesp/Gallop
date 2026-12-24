/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* An HTTP forward proxy for plain http:// requests (absolute-form request line, optional Basic auth).
   https:// through a proxy is not possible: OpenEdge sockets cannot start TLS on an existing CONNECT tunnel
   (the -proxyhost socket parameter is ignored on client sockets), so use NoProxy for https hosts. */
using Gallop.Http.Errors.InvalidUrlError.
using Gallop.Http.ProxyOptions.

block-level on error undo, throw.

class Gallop.Http.ProxyOptions:

    define public property Host as character no-undo get. private set.
    define public property Port as integer no-undo get. private set.
    define public property UserName as character no-undo get. set.
    define public property Password as character no-undo get. set.
    /* Comma list of hosts that bypass the proxy: exact names, ".suffix" domains, or "*" for everything. */
    define public property NoProxy as character no-undo initial "" get. set.

    constructor public ProxyOptions(pcHost as character, piPort as integer):
        assign Host = pcHost  Port = piPort.
    end constructor.

    /* http://[user:password@]host[:port] */
    method public static ProxyOptions Parse(pcUrl as character):
        define variable cRest as character no-undo.
        define variable cAuth as character no-undo.
        define variable cHP as character no-undo.
        define variable oProxy as class ProxyOptions no-undo.
        define variable iPort as integer no-undo.
        iPort = 8080.
        define variable iAt as integer no-undo.
        define variable cPort as character no-undo.

        if lc(pcUrl) begins "https://" then
            undo, throw new InvalidUrlError("https proxies are not supported (OpenEdge sockets cannot tunnel TLS)").
        cRest = (if lc(pcUrl) begins "http://" then substring(pcUrl, 8) else pcUrl).
        if index(cRest, "/") > 0 then cRest = substring(cRest, 1, index(cRest, "/") - 1).
        iAt = r-index(cRest, "@").
        if iAt > 0 then assign cAuth = substring(cRest, 1, iAt - 1)  cHP = substring(cRest, iAt + 1).
        else cHP = cRest.
        if cHP = "" then undo, throw new InvalidUrlError(substitute("Bad proxy URL: &1", pcUrl)).
        if cHP begins "[" then
        do:
            /* bracketed IPv6 literal: [::1] or [::1]:3128 */
            if index(cHP, "]") = 0 then undo, throw new InvalidUrlError(substitute("Bad proxy URL: &1", pcUrl)).
            cPort = substring(cHP, index(cHP, "]") + 1).
            cHP   = substring(cHP, 2, index(cHP, "]") - 2).
            if cPort begins ":" then cPort = substring(cPort, 2).
            else if cPort <> "" then undo, throw new InvalidUrlError(substitute("Bad proxy URL: &1", pcUrl)).
        end.
        else if index(cHP, ":") > 0 then
            assign cPort = substring(cHP, index(cHP, ":") + 1)
                   cHP   = substring(cHP, 1, index(cHP, ":") - 1).
        if cPort <> "" then
        do:
            if length(cPort) > 5 or trim(cPort, "0123456789") <> "" or int64(cPort) < 1 or int64(cPort) > 65535 then
                undo, throw new InvalidUrlError(substitute("Bad proxy port: &1", cPort)).
            iPort = integer(cPort).
        end.
        if cHP = "" then undo, throw new InvalidUrlError(substitute("Bad proxy URL: &1", pcUrl)).
        oProxy = new ProxyOptions(cHP, iPort).
        if cAuth <> ? and cAuth <> "" then
        do:
            oProxy:UserName = Decode(entry(1, cAuth, ":")).
            if index(cAuth, ":") > 0 then oProxy:Password = Decode(substring(cAuth, index(cAuth, ":") + 1)).
        end.
        return oProxy.
    end method.

    method private static character Decode(pcText as character):
        define variable cOut as character no-undo.
        define variable i as integer no-undo.
        define variable cHex as character no-undo.
        cHex = "0123456789ABCDEF".
        do while i < length(pcText):
            i = i + 1.
            if substring(pcText, i, 1) = "%" and i + 2 <= length(pcText) then
            do:
                if index(cHex, caps(substring(pcText, i + 1, 1))) = 0 or index(cHex, caps(substring(pcText, i + 2, 1))) = 0 then
                    undo, throw new InvalidUrlError("Bad percent escape in proxy credentials").
                cOut = cOut + chr((index(cHex, caps(substring(pcText, i + 1, 1))) - 1) * 16
                                  + index(cHex, caps(substring(pcText, i + 2, 1))) - 1).
                i = i + 2.
            end.
            else cOut = cOut + substring(pcText, i, 1).
        end.
        return cOut.
    end method.

    /* Proxy-Authorization value, or ? when no credentials are set. */
    method public character AuthorizationHeader():
        define variable mRaw as memptr no-undo.
        define variable lcIn as longchar no-undo.
        if UserName = ? or UserName = "" then return ?.
        do on error undo, throw:
            lcIn = UserName + ":" + (if Password = ? then "" else Password).
            copy-lob from lcIn to mRaw convert target codepage "utf-8".
            return "Basic " + string(base64-encode(mRaw)).
            finally:
                set-size(mRaw) = 0.
            end finally.
        end.
    end method.

    /* False when pcHost is on the NoProxy list. */
    method public logical AppliesTo(pcHost as character):
        define variable i as integer no-undo.
        define variable cEntry as character no-undo.
        define variable cHost as character no-undo.
        cHost = lc(pcHost).
        do i = 1 to num-entries(NoProxy):
            cEntry = lc(trim(entry(i, NoProxy))).
            if cEntry = "" then next.
            if cEntry = "*" or cEntry = cHost then return false.
            if cEntry begins "." and (cHost = substring(cEntry, 2)
               or (length(cHost) > length(cEntry) and substring(cHost, length(cHost) - length(cEntry) + 1) = cEntry)) then
                return false.
        end.
        return true.
    end method.

end class.
