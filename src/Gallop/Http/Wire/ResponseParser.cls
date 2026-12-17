/* Incremental HTTP/1.x response parser. Feed it bytes as they arrive from the socket, in any
   split; it scans only the header bytes one by one and bulk-copies the body. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Errors.ProtocolError.

block-level on error undo, throw.

class Gallop.Http.Wire.ResponseParser:

    &scoped-define st-head  1
    &scoped-define st-len   2
    &scoped-define st-close 3
    &scoped-define st-done  4

    define private variable iState        as integer    no-undo initial {&st-head}.
    define private variable iMatch        as integer    no-undo. /* progress through CRLFCRLF */
    define private variable lHeadRequest  as logical    no-undo.
    define private variable oHead         as ByteBuffer no-undo.
    define private variable iExpected     as int64      no-undo.

    define public property StatusCode   as integer          no-undo get. private set.
    define public property ReasonPhrase as character        no-undo get. private set.
    define public property HttpVersion  as character        no-undo get. private set.
    define public property Headers      as HeaderCollection no-undo get. private set.
    define public property Body         as ByteBuffer       no-undo get. private set.

    define public property IsHeadersComplete as logical no-undo
        get():
            return iState > {&st-head}.
        end get.

    define public property IsComplete as logical no-undo
        get():
            return iState = {&st-done}.
        end get.

    constructor public ResponseParser():
        this-object(false).
    end constructor.

    /* plHeadRequest: the response answers a HEAD request, so it never has a body. */
    constructor public ResponseParser(plHeadRequest as logical):
        lHeadRequest = plHeadRequest.
        oHead   = new ByteBuffer(1024).
        Headers = new HeaderCollection().
        Body    = new ByteBuffer(1).
    end constructor.

    /* Consume piLength bytes of pmData (from byte 1). */
    method public void Feed(pmData as memptr, piLength as int64):
        define variable j    as int64   no-undo.
        define variable iB   as integer no-undo.
        define variable iPos as int64   no-undo initial 1. /* start of bytes not yet in oHead */

        if iState = {&st-done} then return.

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
            return.
        end.

        if iPos <= piLength then
            FeedBody(pmData, iPos, piLength - iPos + 1).
    end method.

    /* The peer closed the connection. */
    method public void Finish():
        case iState:
            when {&st-head} then
                undo, throw new ProtocolError("Connection closed before the response headers were complete").
            when {&st-len} then
                undo, throw new ProtocolError(substitute("Connection closed after &1 of &2 body bytes",
                                                         Body:Size, iExpected)).
            when {&st-close} then
                iState = {&st-done}.
        end case.
    end method.

    method private void FeedBody(pmData as memptr, piOffset as int64, piLength as int64):
        define variable iTake as int64 no-undo.
        if iState = {&st-len} then
        do:
            iTake = minimum(piLength, iExpected - Body:Size).
            Body:Append(pmData, piOffset, iTake).
            if Body:Size >= iExpected then iState = {&st-done}.
        end.
        else if iState = {&st-close} then
            Body:Append(pmData, piOffset, piLength).
    end method.

    /* oHead holds one complete header block ending in CRLFCRLF. */
    method private void ParseHead():
        define variable cHead   as character no-undo.
        define variable cLine   as character no-undo.
        define variable iPos    as integer   no-undo initial 1.
        define variable iEol    as integer   no-undo.
        define variable iColon  as integer   no-undo.
        define variable cLen    as character no-undo.
        define variable lFirst  as logical   no-undo initial true.

        cHead = string(oHead:AsLongchar("iso8859-1")).
        oHead = new ByteBuffer(1024).
        Headers = new HeaderCollection().

        do while iPos <= length(cHead):
            iEol = index(cHead, chr(13) + chr(10), iPos).
            if iEol = 0 then leave.
            cLine = substring(cHead, iPos, iEol - iPos).
            iPos = iEol + 2.
            if cLine = "" then leave.

            if lFirst then
            do:
                ParseStatusLine(cLine).
                lFirst = false.
            end.
            else
            do:
                iColon = index(cLine, ":").
                if iColon < 2 then
                    undo, throw new ProtocolError(substitute("Malformed header line: &1", cLine)).
                Headers:Add(trim(substring(cLine, 1, iColon - 1)), trim(substring(cLine, iColon + 1))).
            end.
        end.

        /* interim responses (except 101) carry no final answer: wait for the next head */
        if StatusCode >= 100 and StatusCode < 200 and StatusCode <> 101 then return.

        if lHeadRequest or StatusCode < 200 or StatusCode = 204 or StatusCode = 304 then
        do:
            iState = {&st-done}.
            return.
        end.

        if Headers:Has("Transfer-Encoding") and lc(Headers:Get("Transfer-Encoding")) <> "identity" then
            undo, throw new ProtocolError("Transfer-Encoding (chunked) is not supported yet").

        if Headers:Has("Content-Length") then
        do:
            cLen = Headers:Get("Content-Length").
            if cLen = "" or length(cLen) > 18 or trim(cLen, "0123456789") <> "" then
                undo, throw new ProtocolError(substitute("Invalid Content-Length: &1", cLen)).
            iExpected = int64(cLen).
            if iExpected = 0 then
                iState = {&st-done}.
            else
            do:
                Body = new ByteBuffer(iExpected). /* one exact allocation */
                iState = {&st-len}.
            end.
        end.
        else
            iState = {&st-close}.
    end method.

    method private void ParseStatusLine(pcLine as character):
        define variable iSp1 as integer   no-undo.
        define variable iSp2 as integer   no-undo.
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
