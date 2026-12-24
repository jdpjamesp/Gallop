/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Synchronous HTTP client with keep-alive connection reuse. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Compression.ContentDecoder.
using Gallop.Http.Cookies.CookieJar.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.Errors.InvalidRequestError.
using Gallop.Http.ProxyOptions.
using Gallop.Http.Errors.TimeoutError.
using Gallop.Http.Errors.TooManyRedirectsError.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Request.
using Gallop.Http.Response.
using Gallop.Http.Trace.ITraceWriter.
using Gallop.Http.Transport.ConnectionPool.
using Gallop.Http.Transport.ISocketTransport.
using Gallop.Http.Transport.ITransportFactory.
using Gallop.Http.Transport.SocketTransportFactory.
using Gallop.Http.Url.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Http.Wire.ResponseParser.

block-level on error undo, throw.

class Gallop.Http.Client:

    /* Bytes requested per socket read. */
    define public property ReadBufferSize as integer no-undo initial 65536
        get.
        set.

    /* Reuse connections between requests (HTTP/1.1 persistent connections). */
    define public property KeepAlive as logical no-undo initial true
        get.
        set.

    /* Longest wait for data on a connection, in whole seconds (0 = unlimited). ABL socket timeouts are
       whole seconds and values of 1-3 behave as about 2. Connecting is bounded separately by
       ConnectTimeout. */
    define public property ReadTimeout as integer no-undo initial 30
        get.
        set.

    /* Ask for gzip/deflate and decompress such responses (Content-Encoding/Content-Length are then removed from
       Response:Headers; Response:RawHeaders keeps them). Not applied when the request sets its own
       Accept-Encoding: then you get exactly what the server sent. */
    define public property Decompress as logical no-undo initial true
        get.
        set.

    /* Largest response header block, in bytes; a bigger one raises ResponseTooLargeError. */
    define public property MaxHeaderSize as int64 no-undo initial 65536
        get.
        set.

    /* Largest response body on the wire, in bytes (0 = unlimited); a bigger one raises ResponseTooLargeError. A
       Content-Length above the limit is refused before any body byte is read. */
    define public property MaxResponseSize as int64 no-undo initial 0
        get.
        set.

    /* Largest decoded body, in bytes; bigger ones raise DecodedSizeLimitError (decompression-bomb guard). */
    define public property MaxDecodedSize as int64 no-undo initial 536870912
        get.
        set.

    /* Verify gzip CRC-32 / zlib Adler-32 of compressed bodies up to ChecksumLimit compressed bytes. Checking
       costs about 1 us per decoded byte; the gzip length check and full structural validation always apply. */
    define public property VerifyChecksum as logical no-undo initial true
        get.
        set.

    define public property ChecksumLimit as int64 no-undo initial 262144
        get.
        set.

    /* Debug trace sink (unset = tracing off, zero cost). Ready-made writers: LogManagerTraceWriter, FileTraceWriter.
       Traces request/response lines and headers, connection reuse, timings, byte counts, redirects, decoding and
       failures. Secrets are redacted (RedactedHeaders) and bodies are not traced unless TraceBodies is set. */
    define public property Trace as ITraceWriter no-undo
        get.
        set.

    /* Also trace request and response bodies (text types only), each cut to TraceBodyLimit bytes. Bodies can hold
       secrets: only for debugging. */
    /* Query parameters whose values are masked in trace output (comma separated, case-insensitive). */
    define public property RedactedQueryParams as character no-undo
        initial "key,api_key,apikey,token,access_token,auth,password,passwd,secret,client_secret,sig,signature"
        get.
        set.

    define public property TraceBodies as logical no-undo initial false
        get.
        set.

    define public property TraceBodyLimit as integer no-undo initial 1024
        get.
        set.

    /* Header names whose values are replaced by <redacted> in the trace (comma list, case-insensitive). */
    define public property RedactedHeaders as character no-undo
        initial "Authorization,Proxy-Authorization,Cookie,Set-Cookie,X-Api-Key,Api-Key,DB-Api-Key,X-Auth-Token"
        get.
        set.

    /* Forward proxy for http:// requests (see ProxyOptions; https cannot be proxied from OpenEdge sockets). */
    define public property Proxy as ProxyOptions no-undo get. set.

    /* Idle-connection settings (MaxIdlePerHost, IdleTimeoutMs). */
    define public property Pool as ConnectionPool no-undo
        get.
        private set.

    /* Longest a connect (including the TLS handshake) may take, in milliseconds; 0 = OpenEdge default (~40 s). */
    define public property ConnectTimeout as integer no-undo initial 10000
        get.
        set(piMs as integer):
            ConnectTimeout = piMs.
            if valid-object(Pool) then Pool:ConnectTimeoutMs = piMs.
        end set.

    /* TLS settings for https URLs (protocols, ciphers, client certificate, host verification...). */
    define public property Tls as Gallop.Http.Tls.TlsOptions no-undo
        get.
        set(poTls as Gallop.Http.Tls.TlsOptions):
            Tls = poTls.
            if valid-object(Pool) then Pool:Tls = poTls.
        end set.

    /* Deadline for one Execute call including redirects, in whole seconds (0 = none). Checked between
       reads, so it can overrun by up to one read wait. */
    define public property TotalTimeout as integer no-undo initial 0
        get.
        set.

    /* Headers added to every request that does not set them itself. */
    define public property DefaultHeaders as HeaderCollection no-undo
        get.
        private set.

    /* Cookie store. Unknown (the default) means cookies are neither remembered nor sent; assign a
       CookieJar to opt in. */
    define public property Cookies as CookieJar no-undo
        get.
        set.

    /* Follow 301/302/303/307/308 responses that carry a Location header. */
    define public property FollowRedirects as logical no-undo initial true
        get.
        set.

    /* Redirects followed before giving up with TooManyRedirectsError. */
    define public property MaxRedirects as integer no-undo initial 10
        get.
        set.

    define private variable iT0 as int64 no-undo.   /* trace timing of the current exchange */
    define private variable iConnectMs as int64 no-undo.
    define private variable iFirstByteMs as int64 no-undo.
    define private variable iSentBytes as int64 no-undo.
    define private variable iWireBytes as int64 no-undo.   /* response body bytes as received (before decoding) */

    constructor public Client():
        this-object(new SocketTransportFactory()).
    end constructor.

    constructor public Client(poFactory as ITransportFactory):
        Pool = new ConnectionPool(poFactory).
        Pool:ConnectTimeoutMs = ConnectTimeout.
        Tls = new Gallop.Http.Tls.TlsOptions().
        DefaultHeaders = new HeaderCollection().
    end constructor.

    destructor public Client():
        Close().
    end destructor.

    /* Close idle connections. The client stays usable; later requests simply reconnect. */
    method public void Close():
        if valid-object(Pool) then Pool:CloseAll().
    end method.

    method public Response Execute(poRequest as Request):
        if not valid-object(Trace) then return ExecuteCore(poRequest).
        do on error undo, throw:
            return ExecuteCore(poRequest).
            catch e as Progress.Lang.Error:
                TraceLine(substitute("! &1: &2", entry(num-entries(e:GetClass():TypeName, "."), e:GetClass():TypeName, "."),
                                     (if e:NumMessages > 0 then e:GetMessage(1) else ""))).
                undo, throw e.
            end catch.
        end.
    end method.

    method private Response ExecuteCore(poRequest as Request):
        define variable oCurrent as class Request no-undo.
        define variable oResp as class Response no-undo.
        define variable iFollowed as integer no-undo.
        define variable dtDeadline as datetime-tz no-undo.
        dtDeadline = ?.

        if TotalTimeout > 0 then dtDeadline = add-interval(now, TotalTimeout, "seconds").
        oCurrent = WithDefaultHeaders(poRequest).
        do while true:
            oResp = ExecuteOnce(WithCookies(oCurrent), dtDeadline).
            if valid-object(Cookies) then Cookies:Store(oCurrent:Url, oResp:Headers).
            oResp:Url = oCurrent:Url.
            if not FollowRedirects or not IsRedirect(oResp) then return oResp.
            if iFollowed >= MaxRedirects then
                undo, throw new TooManyRedirectsError(substitute("Gave up after &1 redirects (last: &2)",
                                                                 iFollowed, oResp:Headers:Get("Location"))).
            oCurrent = RedirectRequest(oCurrent, oResp).
            iFollowed = iFollowed + 1.
            if valid-object(Trace) then
                TraceLine(substitute("* redirect &1: &2 -> &3", iFollowed, oResp:StatusCode, UrlText(oCurrent:Url))).
        end.
    end method.

    method private Request CopyOf(poRequest as Request):
        define variable oCopy as class Request no-undo.
        oCopy = new Request(poRequest:Method, poRequest:Url).
        define variable i as integer no-undo.
        do i = 1 to poRequest:Headers:Count:
            oCopy:Headers:Add(poRequest:Headers:NameAt(i), poRequest:Headers:ValueAt(i)).
        end.
        oCopy:Body = poRequest:Body.
        oCopy:BodySource = poRequest:BodySource.
        return oCopy.
    end method.

    /* A copy carrying the default headers the request lacks (the caller's request is never modified). */
    method private Request WithDefaultHeaders(poRequest as Request):
        define variable oCopy as class Request no-undo.
        define variable i as integer no-undo.
        if DefaultHeaders:Count = 0 then return poRequest.
        oCopy = CopyOf(poRequest).
        do i = 1 to DefaultHeaders:Count:
            if not oCopy:Headers:Has(DefaultHeaders:NameAt(i)) then
                oCopy:Headers:Add(DefaultHeaders:NameAt(i), DefaultHeaders:ValueAt(i)).
        end.
        return oCopy.
    end method.

    /* A copy with the jar's Cookie header, unless the caller set their own. */
    method private Request WithCookies(poRequest as Request):
        define variable cCookie as character no-undo.
        define variable oCopy as class Request no-undo.
        if not valid-object(Cookies) or poRequest:Headers:Has("Cookie") then return poRequest.
        cCookie = Cookies:HeaderFor(poRequest:Url).
        if cCookie = ? then return poRequest.
        oCopy = CopyOf(poRequest).
        oCopy:Headers:Set("Cookie", cCookie).
        return oCopy.
    end method.

    method private logical IsRedirect(poResp as Response):
        return lookup(string(poResp:StatusCode), "301,302,303,307,308") > 0 and poResp:Headers:Has("Location").
    end method.

    /* The follow-up request: method/body per the status, credentials dropped if the origin changes. */
    method private Request RedirectRequest(poFrom as Request, poResp as Response):
        define variable oUrl as class Url no-undo.
        define variable cMethod as character no-undo.
        define variable lKeepBody as logical no-undo.
        define variable lSameOrg as logical no-undo.
        define variable oNew as class Request no-undo.
        define variable i as integer no-undo.
        define variable cName as character no-undo.

        oUrl     = poFrom:Url:Resolve(poResp:Headers:Get("Location")).
        lSameOrg = poFrom:Url:IsSameOrigin(oUrl).
        cMethod  = poFrom:Method.
        lKeepBody = true.
        case poResp:StatusCode:
            when 303 then
                if cMethod <> "HEAD" then assign cMethod = "GET" lKeepBody = false.
            when 301 or when 302 then
                if cMethod = "POST" then assign cMethod = "GET" lKeepBody = false.
        end case.

        oNew = new Request(cMethod, oUrl).
        do i = 1 to poFrom:Headers:Count:
            cName = poFrom:Headers:NameAt(i).
            if not lKeepBody and lookup(cName, "Content-Type,Content-Length,Content-Encoding,Transfer-Encoding") > 0 then next.
            if not lSameOrg and (lookup(cName, "Authorization,Proxy-Authorization,Cookie,Host") > 0
                                 or lookup(lc(cName), lc(replace(RedactedHeaders, " ", ""))) > 0) then next.   /* API keys etc. too */
            oNew:Headers:Add(cName, poFrom:Headers:ValueAt(i)).
        end.
        if lKeepBody then assign oNew:Body = poFrom:Body  oNew:BodySource = poFrom:BodySource.
        return oNew.
    end method.

    /* Seconds a read may wait now: the read timeout, tightened to what is left of the total deadline. */
    method private integer SecondsAllowed(pdtDeadline as datetime-tz):
        define variable iLeft as integer no-undo.
        if pdtDeadline = ? then return ReadTimeout.
        iLeft = integer(truncate((interval(pdtDeadline, now, "milliseconds") + 999) / 1000, 0)).   /* round up */
        if iLeft <= 0 then
            undo, throw new TimeoutError(substitute("Request exceeded its total timeout of &1 seconds", TotalTimeout)).
        return (if ReadTimeout > 0 and ReadTimeout < iLeft then ReadTimeout else iLeft).
    end method.

    method private Response ExecuteOnce(poRequest as Request, pdtDeadline as datetime-tz):
        define variable oResp as class Response no-undo.
        define variable lRetry as logical no-undo.
        define variable lAuto as logical no-undo.

        define variable oSend as class Request no-undo.
        lAuto = Decompress and not poRequest:Headers:Has("Accept-Encoding").
        oSend = poRequest.
        if lAuto then
        do:
            oSend = CopyOf(poRequest).
            oSend:Headers:Add("Accept-Encoding", "gzip, deflate").
        end.
        oSend = ForProxy(oSend).
        iT0 = etime.
        iSentBytes = 0.
        iConnectMs = 0.
        iFirstByteMs = 0.
        if valid-object(Trace) then TraceRequest(poRequest, oSend).
        oResp = Attempt(oSend, pdtDeadline, output lRetry).
        if lRetry then
        do:
            /* a pooled connection had died quietly: drop its idle siblings and go again, fresh */
            Pool:CloseIdle(HopHost(oSend), HopPort(oSend), HopSecure(oSend)).
            oResp = Attempt(oSend, pdtDeadline, output lRetry).
        end.
        if valid-object(Trace) then TraceResponse(poRequest, oResp).
        if lAuto then oResp = Decoded(oResp).
        if valid-object(Trace) then TraceBody("< ", oResp:Body, oResp:Headers).   /* after decoding: readable */
        if valid-object(Trace) then
            TraceLine(substitute("* done &1 &2 -> &3 in &4 ms (connect &5 ms, first byte &6 ms); sent &7 bytes, received &8 bytes",
                                 poRequest:Method, UrlText(poRequest:Url), oResp:StatusCode, etime - iT0, iConnectMs, iFirstByteMs,
                                 iSentBytes, iWireBytes)).
        return oResp.
    end method.

    /* ---- tracing helpers (only reached when Trace is set) ---- */

    method private void TraceLine(pcLine as character):
        if valid-object(Trace) then Trace:Write("[gallop] " + pcLine).
    end method.

    /* The URL for the trace, with the values of secret-looking query parameters (RedactedQueryParams) masked. */
    method private character UrlText(poUrl as Url):
        define variable cPQ as character no-undo.
        define variable cQuery as character no-undo.
        define variable cOut as character no-undo.
        define variable cPair as character no-undo.
        define variable cHide as character no-undo.
        define variable i as integer no-undo.
        define variable iEq as integer no-undo.
        cPQ = poUrl:PathAndQuery.
        if index(cPQ, "?") > 0 then
        do:
            assign cQuery = substring(cPQ, index(cPQ, "?") + 1)
                   cPQ    = substring(cPQ, 1, index(cPQ, "?") - 1)
                   cHide  = lc(replace(RedactedQueryParams, " ", "")).
            do i = 1 to num-entries(cQuery, "&"):
                cPair = entry(i, cQuery, "&").
                iEq = index(cPair, "=").
                if iEq > 0 and lookup(lc(substring(cPair, 1, iEq - 1)), cHide) > 0 then
                    cPair = substring(cPair, 1, iEq) + "<redacted>".
                cOut = cOut + (if i > 1 then "&" else "") + cPair.
            end.
            cPQ = cPQ + "?" + cOut.
        end.
        return poUrl:Scheme + "://" + poUrl:HostHeader + cPQ.
    end method.

    method private void TraceHeaders(pcPrefix as character, poHeaders as HeaderCollection):
        define variable i as integer no-undo.
        define variable cName as character no-undo.
        define variable cHide as character no-undo.
        cHide = lc(replace(RedactedHeaders, " ", "")).
        do i = 1 to poHeaders:Count:
            cName = poHeaders:NameAt(i).
            TraceLine(pcPrefix + cName + ": " + (if lookup(lc(cName), cHide) > 0 then "<redacted>" else poHeaders:ValueAt(i))).
        end.
    end method.

    /* Body text (capped) when it is readable text; otherwise its size and why it was left out. Never raises an error
       for the body's content: tracing must not fail a request that worked. */
    method private void TraceBody(pcPrefix as character, poBody as ByteBuffer, poHeaders as HeaderCollection):
        define variable cType as character no-undo.
        define variable cCoding as character no-undo.
        define variable cText as character no-undo.
        if not TraceBodies or not valid-object(poBody) then return.
        cType = poHeaders:Get("Content-Type").
        cType = lc(if cType = ? then "" else cType).
        cCoding = poHeaders:Get("Content-Encoding").
        if index(cType, "text") = 0 and index(cType, "json") = 0 and index(cType, "xml") = 0
           and index(cType, "x-www-form-urlencoded") = 0 then
            cText = "<not text, skipped>".
        else if poBody:Size > 0 and cCoding <> ? and cCoding <> "" and cCoding <> "identity" then
            cText = "<" + cCoding + " encoded, skipped>".
        else
        do:
            cText = BodyStart(poBody).
            if cText = ? then cText = "<not valid UTF-8, skipped>".
        end.
        TraceLine(pcPrefix + "body (" + string(poBody:Size) + " bytes): " + cText).
    end method.

    /* The first TraceBodyLimit bytes as text, or ? if they are not UTF-8. */
    method private character BodyStart(poBody as ByteBuffer):
        define variable iLen as int64 no-undo.
        define variable i as integer no-undo.
        define variable cText as character no-undo.
        iLen = minimum(maximum(TraceBodyLimit, 1), 30000, poBody:Size).   /* 30000: the text must fit in a CHARACTER */
        if iLen = 0 then return "".
        /* a cut can land inside a multibyte character, which is at most 4 bytes: back off by up to 3 */
        do i = 0 to (if iLen < poBody:Size then integer(minimum(3, iLen - 1)) else 0):
            cText = Utf8Start(poBody, iLen - i).
            if cText <> ? then return cText.
        end.
        return ?.
    end method.

    method private character Utf8Start(poBody as ByteBuffer, piLength as int64):
        define variable oSlice as class ByteBuffer no-undo.
        oSlice = new ByteBuffer(piLength).
        do on error undo, throw:
            oSlice:AppendSlice(poBody, 1, piLength).
            return string(oSlice:AsLongchar("utf-8")).
            catch e as Progress.Lang.Error:
                return ?.
            end catch.
            finally:
                delete object oSlice.
            end finally.
        end.
    end method.

    method private void TraceRequest(poOriginal as Request, poSent as Request):
        TraceLine(substitute("> &1 &2", poOriginal:Method, UrlText(poOriginal:Url))).
        TraceHeaders("> ", poSent:Headers).
        TraceBody("> ", poOriginal:Body, poSent:Headers).
        if valid-object(poOriginal:BodySource) then TraceLine("> body: streamed (not traced)").
    end method.

    method private void TraceResponse(poRequest as Request, poResp as Response):
        TraceLine(substitute("< &1 &2", poResp:StatusCode, poResp:ReasonPhrase)).
        TraceHeaders("< ", poResp:Headers).
    end method.

    /* The response with its body decompressed, when it carries a Content-Encoding we understand. */
    method private Response Decoded(poResp as Response):
        define variable cCoding as character no-undo.
        define variable oDecoder as class ContentDecoder no-undo.
        define variable oBody as class ByteBuffer no-undo.
        define variable oView as class HeaderCollection no-undo.
        define variable oOld as class ByteBuffer no-undo.
        define variable oDecoded as class Response no-undo.
        define variable i as integer no-undo.
        define variable cName as character no-undo.

        cCoding = poResp:Headers:Get("Content-Encoding").
        if cCoding = ? or poResp:Body:Size = 0 then return poResp.
        oDecoder = new ContentDecoder().
        assign oDecoder:MaxOutput      = MaxDecodedSize
               oDecoder:VerifyChecksum = VerifyChecksum
               oDecoder:ChecksumLimit  = ChecksumLimit.
        do on error undo, throw:
            if not oDecoder:CanDecode(cCoding) then return poResp.
            oBody = oDecoder:Decode(poResp:Body, cCoding).
            oView = new HeaderCollection().
            do i = 1 to poResp:Headers:Count:
                cName = poResp:Headers:NameAt(i).
                if lookup(lc(cName), "content-encoding,content-length") > 0 then next.
                oView:Add(cName, poResp:Headers:ValueAt(i)).
            end.
            if valid-object(Trace) then
                TraceLine(substitute("* decoded &1: &2 -> &3 bytes", cCoding, poResp:Body:Size, oBody:Size)).
            oOld = poResp:Body.
            delete object oOld.            /* the compressed bytes are no longer needed */
            oDecoded = new Response(poResp:StatusCode, poResp:ReasonPhrase, oView, oBody, poResp:Headers).
            oDecoded:Trailers = poResp:Trailers.
            return oDecoded.
            finally:
                delete object oDecoder.
            end finally.
        end.
    end method.

    /* The request as it goes on the wire: through the proxy (absolute-form + Proxy-Authorization) when one applies. */
    method private Request ForProxy(poRequest as Request):
        define variable oCopy as class Request no-undo.
        define variable cAuth as character no-undo.
        if not valid-object(Proxy) or not Proxy:AppliesTo(poRequest:Url:Host) then return poRequest.
        if poRequest:Url:IsSecure then
            undo, throw new ConnectError(substitute("Cannot reach &1 through the proxy &2:&3: OpenEdge sockets cannot tunnel TLS (CONNECT). Add the host to Proxy:NoProxy to connect directly.",
                                                    poRequest:Url:Host, Proxy:Host, Proxy:Port)).
        oCopy = CopyOf(poRequest).
        oCopy:AbsoluteForm = true.
        cAuth = Proxy:AuthorizationHeader().
        if cAuth <> ? and not oCopy:Headers:Has("Proxy-Authorization") then oCopy:Headers:Set("Proxy-Authorization", cAuth).
        return oCopy.
    end method.

    method private character HopHost(poRequest as Request):
        return (if poRequest:AbsoluteForm then Proxy:Host else poRequest:Url:Host).
    end method.

    method private integer HopPort(poRequest as Request):
        return (if poRequest:AbsoluteForm then Proxy:Port else poRequest:Url:Port).
    end method.

    method private logical HopSecure(poRequest as Request):
        return (if poRequest:AbsoluteForm then false else poRequest:Url:IsSecure).
    end method.

    /* One try. plRetry is set (and ? returned) only when a reused connection of an idempotent request
       turned out dead before any response byte arrived; that is safe to repeat. */
    method private Response Attempt(poRequest as Request, pdtDeadline as datetime-tz, output plRetry as logical):
        define variable oTransport as class ISocketTransport no-undo.
        define variable oParser as class ResponseParser no-undo.
        define variable oResp as class Response no-undo.
        define variable mBuf as memptr no-undo.
        define variable iRead as int64 no-undo.
        define variable lReused as logical no-undo.
        define variable lKeep as logical no-undo.
        define variable lGotBytes as logical no-undo.
        define variable lPoolIt as logical no-undo.
        define variable lRetryable as logical no-undo.
        define variable iIdleLimit as int64 no-undo.
        define variable iSentAt as int64 no-undo.

        plRetry = false.
        SecondsAllowed(pdtDeadline).            /* already out of time? */
        lKeep = KeepAlive and not WantsClose(poRequest).
        iConnectMs = etime.
        oTransport = Pool:Acquire(HopHost(poRequest), HopPort(poRequest), HopSecure(poRequest), output lReused).
        iConnectMs = etime - iConnectMs.
        if valid-object(Trace) then
            TraceLine(substitute("* &1 connection to &2:&3&4", (if lReused then "reused" else "new"), HopHost(poRequest),
                                 HopPort(poRequest), (if HopSecure(poRequest) then " (tls)" else ""))).
        lRetryable = lReused and IsIdempotent(poRequest:Method).

        /* Whatever happens below, the buffer is freed and the transport is pooled or closed. */
        do on error undo, throw:
            oParser = new ResponseParser(poRequest:Method = "HEAD").
            assign oParser:MaxHeaderSize = MaxHeaderSize
                   oParser:MaxBodySize   = MaxResponseSize.
            set-size(mBuf) = ReadBufferSize.

            do on error undo, throw:
                SendRequest(oTransport, poRequest, lKeep).
                catch e as Progress.Lang.Error:
                    /* a stale socket fails the write; a bad request or a timeout would fail again on a fresh one */
                    if lRetryable and not type-of(e, InvalidRequestError) and not type-of(e, TimeoutError) then
                    do:
                        plRetry = true.
                        return ?.
                    end.
                    /* rejected before a single byte was written (a bad header, say): the socket is still clean */
                    if type-of(e, InvalidRequestError) and iSentBytes = 0 then lPoolIt = lKeep.
                    undo, throw e.
                end catch.
            end.

            iSentAt = etime.
            do while not oParser:IsComplete:
                oTransport:SetReadTimeout(SecondsAllowed(pdtDeadline)).
                iRead = oTransport:Read(mBuf, ReadBufferSize).
                if not lGotBytes and iRead > 0 then iFirstByteMs = etime - iSentAt.
                if iRead = 0 then
                do:
                    if lRetryable and not lGotBytes then
                    do:
                        plRetry = true.
                        return ?.
                    end.
                    oParser:Finish().
                end.
                else
                do:
                    lGotBytes = true.
                    oParser:Feed(mBuf, iRead).
                end.
            end.

            lPoolIt = lKeep and oParser:IsReusable.
            if lPoolIt and oParser:KeepAliveTimeoutSeconds <> ? then
            do:
                /* the peer's "Keep-Alive: timeout=N": stop using the socket a little before it would close it */
                iIdleLimit = oParser:KeepAliveTimeoutSeconds * 1000 - 500.
                if iIdleLimit <= 0 then lPoolIt = false.
            end.
            finally:
                set-size(mBuf) = 0.
                if lPoolIt then
                    Pool:Release(HopHost(poRequest), HopPort(poRequest), HopSecure(poRequest), oTransport, true, iIdleLimit).
                else
                    oTransport:Close().
            end finally.
        end.

        iWireBytes = oParser:Body:Size.
        oResp = new Response(oParser:StatusCode, oParser:ReasonPhrase, oParser:Headers, oParser:Body).
        oResp:Trailers = oParser:Trailers.
        return oResp.
    end method.

    /* The request bytes: head plus inline body, or head followed by the streamed body in chunks. */
    method private void SendRequest(poTransport as ISocketTransport, poRequest as Request, plKeep as logical):
        define variable oChunk as class ByteBuffer no-undo.
        define variable oHead as class ByteBuffer no-undo.
        define variable iGot as int64 no-undo.
        if not valid-object(poRequest:BodySource) then
        do:
            oHead = Gallop.Http.Wire.RequestWriter:Write(poRequest, plKeep).
            iSentBytes = iSentBytes + oHead:Size.
            poTransport:Write(oHead).
            return.
        end.
        oHead = Gallop.Http.Wire.RequestWriter:WriteHead(poRequest, plKeep).
        iSentBytes = iSentBytes + oHead:Size.
        poTransport:Write(oHead).
        poRequest:BodySource:Reset().
        oChunk = new ByteBuffer(ReadBufferSize).
        do on error undo, throw:
            repeat:
                iGot = poRequest:BodySource:ReadChunk(oChunk, ReadBufferSize).
                if iGot = 0 then leave.
                iSentBytes = iSentBytes + oChunk:Size.
                poTransport:Write(oChunk).
                oChunk:Clear().
            end.
            finally:
                delete object oChunk.
            end finally.
        end.
    end method.

    method private logical WantsClose(poRequest as Request):
        define variable cConn as character no-undo.
        cConn = poRequest:Headers:Get("Connection").
        if cConn = ? then return false.
        return lookup("close", replace(lc(cConn), " ", "")) > 0.
    end method.

    method private logical IsIdempotent(pcMethod as character):
        return lookup(pcMethod, "GET,HEAD,PUT,DELETE,OPTIONS,TRACE") > 0.
    end method.

end class.
