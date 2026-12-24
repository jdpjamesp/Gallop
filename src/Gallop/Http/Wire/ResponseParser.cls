/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Incremental HTTP/1.x response parser. Feed it bytes as they arrive from the socket, in any
   split; it scans only the header bytes one by one and bulk-copies the body. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Errors.ProtocolError.
using Gallop.Http.Errors.ResponseTooLargeError.

block-level on error undo, throw.

class Gallop.Http.Wire.ResponseParser:

    &scoped-define st-head  1
    &scoped-define st-len   2
    &scoped-define st-close 3
    &scoped-define st-done  4
    &scoped-define st-chunk-size 5   /* reading a "<hex>[;ext]" line */
    &scoped-define st-chunk-data 6   /* copying chunk bytes */
    &scoped-define st-chunk-end  7   /* expecting the CRLF after chunk data */
    &scoped-define st-trailer    8   /* reading trailer lines up to the blank line */

    define private variable iState as integer no-undo initial {&st-head}.
    define private variable iMatch as integer no-undo. /* progress through CRLFCRLF */
    define private variable lHeadRequest as logical no-undo.
    define private variable oHead as class ByteBuffer no-undo.
    define private variable iExpected as int64 no-undo.
    define private variable cLine as character no-undo. /* current chunk/trailer line */
    define private variable iChunkLeft as int64 no-undo. /* bytes left in the current chunk */
    define private variable iSizeVal as int64 no-undo. /* chunk size being parsed */
    define private variable iSizeDigits as integer no-undo.
    define private variable iSizeMode as integer no-undo. /* 0 leading, 1 digits, 2 trailing space, 3 extension */
    define private variable iSizeLen as integer no-undo. /* bytes in the size line so far */
    /* Fast path: servers repeat the same size line, so the last "<end of chunk>CRLF<size line>CRLF" bytes are remembered
       and matched with one compare instead of a byte walk. Any difference falls back to the byte parser. */
    define private variable cLastSep as character no-undo.
    define private variable iLastSepLen as integer no-undo.
    define private variable iLastVal as int64 no-undo.
    define private variable iSepStart as int64 no-undo initial ?.
    define private variable iLineStart as int64 no-undo initial ?.
    define private variable lKeepAlive as logical no-undo. /* peer allows connection reuse */

    define public property StatusCode   as integer          no-undo get. private set.
    define public property ReasonPhrase as character        no-undo get. private set.
    define public property HttpVersion  as character        no-undo get. private set.
    define public property Headers      as HeaderCollection no-undo get. private set.
    define public property Body         as ByteBuffer       no-undo get. private set.

    /* Seconds from the peer's "Keep-Alive: timeout=N" hint, or ? when it gave none. */
    define public property KeepAliveTimeoutSeconds as integer no-undo initial ? get. private set.

    define public property IsHeadersComplete as logical no-undo
        get():
            return iState > {&st-head}.
        end get.

    /* Bytes that arrived after the end of the response (should be none on a healthy connection). */
    define public property ExtraBytes as int64 no-undo get. private set.

    /* True when the response is complete, framed exactly, and the peer allows reuse of the connection. */
    define public property IsReusable as logical no-undo
        get():
            return iState = {&st-done} and lKeepAlive and ExtraBytes = 0.
        end get.

    /* Chunked and read-until-close bodies have no size hint, so doubling one buffer would copy the data several times.
       Instead they are collected in fixed segments and copied once, exactly sized, when the body ends. */
    define public property SegmentSize as int64 no-undo initial 4194304 get. set.
    /* Limits against a hostile or broken server. MaxBodySize 0 = unlimited. A Content-Length above PreallocLimit is not
       allocated up front (the announcement could be a lie); such bodies are gathered in segments as the bytes arrive. */
    define public property MaxHeaderSize as int64 no-undo initial 65536 get. set.
    define public property MaxBodySize   as int64 no-undo initial 0 get. set.
    define public property PreallocLimit as int64 no-undo initial 268435456 get. set.
    /* Chunked trailers, all of them. Those that are safe also appear in Headers (see AddTrailer). */
    define public property Trailers as HeaderCollection no-undo get. private set.
    define private variable iBodyTotal as int64 no-undo.
    define private variable lSegLen as logical no-undo.   /* sized body gathered in segments (very large Content-Length) */
    define private variable oCur as class ByteBuffer no-undo.
    /* full body segments, oldest first (the 12.8 original uses a generic List) */
    define private temp-table ttSegment no-undo
        field SegmentNo as integer
        field Segment   as Progress.Lang.Object
        index idxNo is primary unique SegmentNo.
    define private variable iSegments as integer no-undo.

    define public property IsComplete as logical no-undo
        get():
            return iState = {&st-done}.
        end get.

    constructor public ResponseParser():
        this-object(false).
    end constructor.

    destructor public ResponseParser():
        DiscardSegments().
    end destructor.

    /* plHeadRequest: the response answers a HEAD request, so it never has a body. */
    constructor public ResponseParser(plHeadRequest as logical):
        lHeadRequest = plHeadRequest.
        oHead   = new ByteBuffer(1024).
        Headers = new HeaderCollection().
        Trailers = new HeaderCollection().
        Body    = new ByteBuffer(1).
    end constructor.

    /* Consume piLength bytes of pmData (from byte 1). */
    method public void Feed(pmData as memptr, piLength as int64):
        define variable j as int64 no-undo.
        define variable iB as integer no-undo.
        define variable iPos as int64 no-undo. /* start of bytes not yet in oHead */
        iPos = 1.

        if iState = {&st-done} then
        do:
            ExtraBytes = ExtraBytes + piLength.
            return.
        end.

        if iState = {&st-head} then
        do j = 1 to piLength:
            iB = get-byte(pmData, j).
            if iB = 13 then
                iMatch = (if iMatch = 2 then 3 else 1).
            else if iB = 10 and (iMatch = 1 or iMatch = 3) then
                iMatch = iMatch + 1.
            else
                iMatch = 0.

            if iMatch = 4 then
            do:
                oHead:Append(pmData, iPos, j - iPos + 1).
                if oHead:Size > MaxHeaderSize then
                    undo, throw new ResponseTooLargeError(substitute("Response headers exceed &1 bytes", MaxHeaderSize)).
                iPos   = j + 1.
                iMatch = 0.
                ParseHead().
                if iState <> {&st-head} then leave.
            end.
        end.

        if iState = {&st-head} then
        do:
            /* header block still incomplete: stash what we have */
            oHead:Append(pmData, iPos, piLength - iPos + 1).
            if oHead:Size > MaxHeaderSize then
                undo, throw new ResponseTooLargeError(substitute("Response headers exceed &1 bytes", MaxHeaderSize)).
            return.
        end.

        if iPos <= piLength then
        do:
            if iState = {&st-done} then
                ExtraBytes = ExtraBytes + piLength - iPos + 1.
            else
                FeedBody(pmData, iPos, piLength - iPos + 1).
        end.
    end method.

    /* The peer closed the connection. */
    method public void Finish():
        case iState:
            when {&st-head} then
                undo, throw new ProtocolError("Connection closed before the response headers were complete").
            when {&st-len} then
                undo, throw new ProtocolError(substitute("Connection closed after &1 of &2 body bytes",
                                                         BodyBytes(), iExpected)).
            when {&st-close} then
                assign iState = {&st-done}.
            when {&st-chunk-size} or when {&st-chunk-data} or when {&st-chunk-end} or when {&st-trailer} then
                undo, throw new ProtocolError("Connection closed before the final chunk").
        end case.
        if iState = {&st-done} then Assemble().
    end method.

    /* Append body bytes of an unsized body (chunked or read-until-close) to the current segment. */
    method private void AppendBody(pmData as memptr, piOffset as int64, piLength as int64):
        iBodyTotal = iBodyTotal + piLength.
        if MaxBodySize > 0 and iBodyTotal > MaxBodySize then
            undo, throw new ResponseTooLargeError(substitute("Response body exceeds &1 bytes", MaxBodySize)).
        if oCur:Size + piLength > SegmentSize and oCur:Size > 0 then
        do:
            iSegments = iSegments + 1.
            create ttSegment.
            assign ttSegment.SegmentNo = iSegments
                   ttSegment.Segment   = oCur.
            oCur = new ByteBuffer(maximum(SegmentSize, piLength)).
        end.
        oCur:Append(pmData, piOffset, piLength).
    end method.

    /* The body is complete: join the segments into one exactly sized buffer, releasing each as soon as it is copied. */
    method private void Assemble():
        define variable oAll as class ByteBuffer no-undo.
        define variable oSeg as class ByteBuffer no-undo.
        define variable iTotal as int64 no-undo.
        if iSegments = 0 then return.
        do on error undo, throw:
            for each ttSegment on error undo, throw:
                oSeg = cast(ttSegment.Segment, ByteBuffer).
                iTotal = iTotal + oSeg:Size.
            end.
            iTotal = iTotal + oCur:Size.
            oAll = new ByteBuffer(maximum(iTotal, 1)).
            for each ttSegment by ttSegment.SegmentNo on error undo, throw:
                oSeg = cast(ttSegment.Segment, ByteBuffer).
                oAll:AppendBuffer(oSeg).
                delete object oSeg.
                delete ttSegment.
            end.
            iSegments = 0.
            oAll:AppendBuffer(oCur).
            delete object oCur.
            assign oCur = ?  Body = oAll.
            catch e as Progress.Lang.Error:
                DiscardSegments().
                undo, throw e.
            end catch.
        end.
    end method.

    /* Free any collected segments (error paths and the destructor). */
    method private void DiscardSegments():
        for each ttSegment:
            if valid-object(ttSegment.Segment) then delete object ttSegment.Segment.
            delete ttSegment.
        end.
        iSegments = 0.
    end method.

    method private int64 BodyBytes():
        return (if lSegLen then iBodyTotal else Body:Size).
    end method.

    method private void FeedBody(pmData as memptr, piOffset as int64, piLength as int64):
        define variable iTake as int64 no-undo.
        if iState = {&st-len} then
        do:
            iTake = minimum(piLength, iExpected - BodyBytes()).
            if lSegLen then
                AppendBody(pmData, piOffset, iTake).
            else
                Body:Append(pmData, piOffset, iTake).
            ExtraBytes = ExtraBytes + piLength - iTake.
            if BodyBytes() >= iExpected then
            do:
                iState = {&st-done}.
                Assemble().
            end.
        end.
        else if iState = {&st-close} then
            AppendBody(pmData, piOffset, piLength).
        else
            FeedChunked(pmData, piOffset, piLength).
    end method.

    /* Chunk data is bulk-copied; only the size/trailer lines are scanned byte by byte. */
    method private void FeedChunked(pmData as memptr, piOffset as int64, piLength as int64):
        define variable iPos as int64 no-undo.
        define variable iEnd as int64 no-undo.
        define variable iTake as int64 no-undo.
        define variable iB as integer no-undo.
        define variable iDig as integer no-undo.
        iPos = piOffset.
        iEnd = piOffset + piLength - 1.
        assign iSepStart = ?  iLineStart = ?.
        do while iPos <= iEnd and iState <> {&st-done}:
            if iState = {&st-chunk-data} then
            do:
                iTake = minimum(iEnd - iPos + 1, iChunkLeft).
                if oCur:Size + iTake > SegmentSize and oCur:Size > 0 or MaxBodySize > 0 then
                    AppendBody(pmData, iPos, iTake).
                else
                do:
                    oCur:Append(pmData, iPos, iTake).
                    iBodyTotal = iBodyTotal + iTake.
                end.
                assign iPos       = iPos + iTake
                       iChunkLeft = iChunkLeft - iTake.
                if iChunkLeft = 0 then
                    assign iState    = {&st-chunk-end}
                           iSepStart = iPos.
            end.
            else if iState = {&st-chunk-end} and iLastSepLen > 0 and iEnd - iPos + 1 >= iLastSepLen
                    and get-string(pmData, iPos, iLastSepLen) = cLastSep then
                /* the usual case: same separator and size line as last time */
                assign iPos       = iPos + iLastSepLen
                       iChunkLeft = iLastVal
                       iState     = {&st-chunk-data}.
            else if iState = {&st-chunk-size} then
            do:
                /* "<hex>[;ext]" parsed straight from the bytes: no string building on the per-chunk path. */
                iB = get-byte(pmData, iPos).
                iPos = iPos + 1.
                iSizeLen = iSizeLen + 1.
                if iSizeLen = 1 then iLineStart = iPos - 1.
                if iSizeLen > 8192 then
                    undo, throw new ProtocolError("Chunk size line is too long").
                if iB = 10 then
                do:
                    if iSizeDigits = 0 then
                        undo, throw new ProtocolError("Invalid chunk size: empty").
                    if iSepStart <> ? and iLineStart <> ? and iSizeVal > 0 and iSizeLen < 40 then
                        assign cLastSep    = get-string(pmData, iSepStart, iPos - iSepStart)
                               iLastSepLen = iPos - iSepStart
                               iLastVal    = iSizeVal.
                    assign iChunkLeft = iSizeVal
                           iState     = (if iChunkLeft = 0 then {&st-trailer} else {&st-chunk-data})
                           iSizeVal = 0  iSizeDigits = 0  iSizeMode = 0  iSizeLen = 0
                           cLine = "".
                end.
                else if iSizeMode = 3 then
                    next.   /* inside an extension: ignored */
                else if iB = 32 or iB = 9 or iB = 13 then
                do:
                    if iSizeDigits > 0 then iSizeMode = 2.
                end.
                else if iB = 59 then
                    iSizeMode = 3.
                else
                do:
                    if iB >= 48 and iB <= 57 then iDig = iB - 48.
                    else if iB >= 65 and iB <= 70 then iDig = iB - 55.
                    else if iB >= 97 and iB <= 102 then iDig = iB - 87.
                    else iDig = -1.
                    if iDig < 0 or iSizeMode = 2 or iSizeDigits >= 15 then
                        undo, throw new ProtocolError(substitute("Invalid chunk size (byte &1)", iB)).
                    assign iSizeVal    = iSizeVal * 16 + iDig
                           iSizeDigits = iSizeDigits + 1
                           iSizeMode   = 1.
                end.
            end.
            else if iState = {&st-chunk-end} then
            do:
                /* the CRLF (or bare LF) that closes the chunk data */
                iB = get-byte(pmData, iPos).
                iPos = iPos + 1.
                if iB = 10 then
                    iState = {&st-chunk-size}.
                else if iB <> 13 then
                    undo, throw new ProtocolError("Chunk data is not followed by CRLF").
            end.
            else
            do:
                iB = get-byte(pmData, iPos).
                iPos = iPos + 1.
                if iB = 10 then
                    ChunkLine().
                else
                do:
                    if length(cLine) >= 8192 then
                        undo, throw new ProtocolError("Chunk or trailer line is too long").
                    cLine = cLine + (if iB >= 32 and iB < 127 or iB = 13 then chr(iB) else "?").
                end.
            end.
        end.
        if iPos <= iEnd then
            ExtraBytes = ExtraBytes + iEnd - iPos + 1.
        if iState = {&st-done} then Assemble().
    end method.

    /* cLine holds one complete trailer line (LF seen); size lines and chunk ends are parsed from bytes. */
    method private void ChunkLine():
        if length(cLine) > 0 and substring(cLine, length(cLine), 1) = chr(13) then
            cLine = substring(cLine, 1, length(cLine) - 1).
        if cLine = "" then
            iState = {&st-done}.
        else
            AddTrailer(cLine).
        cLine = "".
    end method.

    /* Trailers arrive after the body, when the headers have already been acted on. RFC 9110 6.5.1: ignore those that
       would change framing, routing, auth or payload handling. All trailers stay available in Trailers; only the safe
       ones are also added to Headers. */
    method private void AddTrailer(pcLine as character):
        define variable iColon as integer no-undo.
        define variable cName as character no-undo.
        define variable cValue as character no-undo.
        iColon = index(pcLine, ":").
        if iColon < 2 then
            undo, throw new ProtocolError(substitute("Malformed header line: &1", pcLine)).
        assign cName  = trim(substring(pcLine, 1, iColon - 1))
               cValue = trim(substring(pcLine, iColon + 1)).
        Trailers:Add(cName, cValue).
        if lookup(lc(cName), "content-length,content-encoding,transfer-encoding,content-type,content-range,content-language,content-location,"
                  + "set-cookie,set-cookie2,authorization,proxy-authorization,proxy-authenticate,www-authenticate,host,location,"
                  + "trailer,connection,keep-alive,te,upgrade,cache-control,expires,vary,date,retry-after,age") = 0 then
            Headers:Add(cName, cValue).
    end method.

    method private void AddHeaderLine(pcLine as character):
        define variable iColon as integer no-undo.
        iColon = index(pcLine, ":").
        if iColon < 2 then
            undo, throw new ProtocolError(substitute("Malformed header line: &1", pcLine)).
        Headers:Add(trim(substring(pcLine, 1, iColon - 1)), trim(substring(pcLine, iColon + 1))).
    end method.

    /* oHead holds one complete header block ending in CRLFCRLF. */
    method private void ParseHead():
        define variable cHead as character no-undo.
        define variable cHeadLine as character no-undo.
        define variable iPos as integer no-undo.
        iPos = 1.
        define variable iEol as integer no-undo.
        define variable cLen as character no-undo.
        define variable cCoding as character no-undo.
        define variable lFirst as logical no-undo.
        lFirst = true.
        define variable cPending as character no-undo.   /* header line waiting to see if the next one continues it */

        cHead = string(oHead:AsLongchar("iso8859-1")).
        oHead = new ByteBuffer(1024).
        Headers = new HeaderCollection().

        do while iPos <= length(cHead):
            iEol = index(cHead, chr(13) + chr(10), iPos).
            if iEol = 0 then leave.
            cHeadLine = substring(cHead, iPos, iEol - iPos).
            iPos = iEol + 2.
            if cHeadLine = "" then leave.

            if lFirst then
            do:
                ParseStatusLine(cHeadLine).
                lFirst = false.
            end.
            else if (cHeadLine begins " " or cHeadLine begins chr(9)) and cPending <> "" then
                cPending = cPending + " " + trim(cHeadLine).      /* obsolete line folding (RFC 9112 5.2) */
            else
            do:
                if cPending <> "" then AddHeaderLine(cPending).
                cPending = cHeadLine.
            end.
        end.
        if cPending <> "" then AddHeaderLine(cPending).

        /* interim responses (except 101) carry no final answer: wait for the next head */
        if StatusCode >= 100 and StatusCode < 200 and StatusCode <> 101 then return.

        lKeepAlive = KeepAliveAllowed().
        ReadKeepAliveHint().

        if lHeadRequest or StatusCode < 200 or StatusCode = 204 or StatusCode = 304 then
        do:
            iState = {&st-done}.
            return.
        end.

        if Headers:Has("Transfer-Encoding") then
        do:
            cCoding = lc(trim(Headers:Get("Transfer-Encoding"))).
            if cCoding = "chunked" then
            do:
                /* Transfer-Encoding overrides Content-Length (RFC 9112 6.3); having both is a framing red flag
                   (RFC 9112 6.1), so the connection is not reused. */
                if Headers:Has("Content-Length") then lKeepAlive = false.
                assign Body   = new ByteBuffer(16384)
                       oCur   = Body
                       iState = {&st-chunk-size}
                       cLine  = "".
                return.
            end.
            if cCoding <> "identity" then
                undo, throw new ProtocolError(substitute("Unsupported Transfer-Encoding: &1", cCoding)).
        end.

        if Headers:Has("Content-Length") then
        do:
            cLen = SingleContentLength(Headers:Get("Content-Length")).
            if cLen = "" or length(cLen) > 18 or trim(cLen, "0123456789") <> "" then
                undo, throw new ProtocolError(substitute("Invalid Content-Length: &1", cLen)).
            iExpected = int64(cLen).
            if iExpected = 0 then
                iState = {&st-done}.
            else
            do:
                if MaxBodySize > 0 and iExpected > MaxBodySize then
                    undo, throw new ResponseTooLargeError(substitute("Content-Length &1 exceeds the limit of &2 bytes", iExpected, MaxBodySize)).
                if iExpected > PreallocLimit then
                    /* too big to trust: gather in segments as the bytes actually arrive */
                    assign Body    = new ByteBuffer(SegmentSize)
                           oCur    = Body
                           lSegLen = true.
                else
                    Body = new ByteBuffer(iExpected). /* one exact allocation */
                iState = {&st-len}.
            end.
        end.
        else
            assign iState     = {&st-close}
                   oCur       = Body
                   lKeepAlive = false.   /* the end of the body is the end of the connection */
    end method.

    /* Some proxies repeat Content-Length ("5, 5" or two lines). Identical values are one value (RFC 9110 8.6);
       differing ones are a framing attack or bug. */
    method private character SingleContentLength(pcValue as character):
        define variable cFirst as character no-undo.
        define variable i as integer no-undo.
        if index(pcValue, ",") = 0 then return pcValue.
        cFirst = trim(entry(1, pcValue)).
        do i = 2 to num-entries(pcValue):
            if trim(entry(i, pcValue)) <> cFirst then
                undo, throw new ProtocolError(substitute("Conflicting Content-Length values: &1", pcValue)).
        end.
        return cFirst.
    end method.

    /* "Keep-Alive: timeout=5, max=100": remember the timeout; max=1 (or 0) means the peer closes after this response. */
    method private void ReadKeepAliveHint():
        define variable cHint as character no-undo.
        define variable i as integer no-undo.
        define variable cPart as character no-undo.
        cHint = Headers:Get("Keep-Alive").
        if cHint = ? then return.
        do i = 1 to num-entries(cHint):
            cPart = lc(trim(entry(i, cHint))).
            if cPart begins "timeout=" and trim(substring(cPart, 9), "0123456789") = "" and length(substring(cPart, 9)) > 0
               and length(substring(cPart, 9)) <= 9 then
                KeepAliveTimeoutSeconds = integer(substring(cPart, 9)).
            else if cPart begins "max=" and trim(substring(cPart, 5), "0123456789") = "" and length(substring(cPart, 5)) > 0
                    and length(substring(cPart, 5)) <= 9 then
                if integer(substring(cPart, 5)) <= 1 then lKeepAlive = false.
        end.
    end method.

    /* HTTP/1.1 is persistent unless "Connection: close"; HTTP/1.0 only with "Connection: keep-alive". */
    method private logical KeepAliveAllowed():
        define variable cConn as character no-undo.
        if StatusCode = 101 then return false.
        cConn = Headers:Get("Connection").
        cConn = (if cConn = ? then "" else replace(lc(cConn), " ", "")).
        if HttpVersion = "HTTP/1.0" then
            return lookup("keep-alive", cConn) > 0.
        return lookup("close", cConn) = 0.
    end method.

    method private void ParseStatusLine(pcLine as character):
        define variable iSp1 as integer no-undo.
        define variable iSp2 as integer no-undo.
        define variable cCode as character no-undo.

        iSp1 = index(pcLine, " ").
        if not pcLine begins "HTTP/" or iSp1 = 0 then
            undo, throw new ProtocolError(substitute("Malformed status line: &1", pcLine)).
        HttpVersion = substring(pcLine, 1, iSp1 - 1).
        iSp2 = index(pcLine, " ", iSp1 + 1).
        if iSp2 = 0 then
            assign cCode        = substring(pcLine, iSp1 + 1)
                   ReasonPhrase = "".
        else
            assign cCode        = substring(pcLine, iSp1 + 1, iSp2 - iSp1 - 1)
                   ReasonPhrase = substring(pcLine, iSp2 + 1).
        if length(cCode) <> 3 or trim(cCode, "0123456789") <> "" then
            undo, throw new ProtocolError(substitute("Malformed status line: &1", pcLine)).
        StatusCode = integer(cCode).
    end method.

end class.
