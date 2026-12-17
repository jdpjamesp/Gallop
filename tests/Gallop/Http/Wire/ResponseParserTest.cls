using OpenEdge.Core.Assert.
using Gallop.Http.Wire.ResponseParser.
using Gallop.Http.Support.Bytes.
using Gallop.Http.ByteBuffer.

block-level on error undo, throw.

class Gallop.Http.Wire.ResponseParserTest:

    define private variable cCrLf as character no-undo.

    constructor public ResponseParserTest():
        cCrLf = chr(13) + chr(10).
    end constructor.

    method private void FeedText(poParser as ResponseParser, pcData as character):
        define variable mData as memptr no-undo.
        mData = Bytes:Of(pcData).
        poParser:Feed(mData, get-size(mData)).
        set-size(mData) = 0.
    end method.

    @Test.
    method public void ParsesStatusLineAndHeaders():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 404 Not Found" + cCrLf +
                     "Content-Type:  text/plain " + cCrLf +
                     "X-Dup: a" + cCrLf + "X-Dup: b" + cCrLf +
                     "Content-Length: 0" + cCrLf + cCrLf).
        Assert:Equals(404, oP:StatusCode).
        Assert:Equals("Not Found", oP:ReasonPhrase).
        Assert:Equals("HTTP/1.1", oP:HttpVersion).
        Assert:Equals("text/plain", oP:Headers:Get("content-type")).
        Assert:Equals("a, b", oP:Headers:Get("X-Dup")).
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test.
    method public void ReadsContentLengthBodyInOneFeed():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hello", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ReadsBodyWhenFedOneByteAtATime():
        define variable oP    as ResponseParser no-undo.
        define variable cFull as character      no-undo.
        define variable i     as integer        no-undo.
        oP = new ResponseParser().
        cFull = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 11" + cCrLf + cCrLf + "hello world".
        do i = 1 to length(cFull):
            Assert:IsFalse(oP:IsComplete).
            FeedText(oP, substring(cFull, i, 1)).
        end.
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hello world", oP:Body:AsCharacter()).
        Assert:Equals(200, oP:StatusCode).
    end method.

    @Test.
    method public void IncompleteUntilAllBodyBytesArrive():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 10" + cCrLf + cCrLf + "12345").
        Assert:IsFalse(oP:IsComplete).
        Assert:IsTrue(oP:IsHeadersComplete).
        FeedText(oP, "67890").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("1234567890", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void IgnoresBytesBeyondContentLength():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + cCrLf + "abcEXTRA").
        Assert:Equals("abc", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void NoBodyFor204EvenWithoutContentLength():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 204 No Content" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(0, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void HeadResponseHasNoBodyDespiteContentLength():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser(true).
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1000" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(0, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void SkipsInterim100Continue():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 100 Continue" + cCrLf + cCrLf +
                     "HTTP/1.1 201 Created" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf + "ok").
        Assert:Equals(201, oP:StatusCode).
        Assert:Equals("ok", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void WithoutLengthBodyRunsUntilFinish():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + cCrLf + "part one ").
        Assert:IsFalse(oP:IsComplete).
        FeedText(oP, "part two").
        Assert:IsFalse(oP:IsComplete).
        oP:Finish().
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("part one part two", oP:Body:AsCharacter()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishBeforeContentLengthSatisfiedIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 10" + cCrLf + cCrLf + "short").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishBeforeHeadersCompleteIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Le").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void MalformedStatusLineIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "NOT-HTTP garbage" + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void NonNumericContentLengthIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: abc" + cCrLf + cCrLf).
    end method.

    method private character ToHex(piValue as integer):
        define variable cHex as character no-undo.
        define variable iVal as integer   no-undo.
        iVal = piValue.
        repeat:
            cHex = substring("0123456789abcdef", iVal mod 16 + 1, 1) + cHex.
            iVal = truncate(iVal / 16, 0).
            if iVal = 0 then leave.
        end.
        return cHex.
    end method.

    method private character ChunkedHead():
        return "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf.
    end method.

    @Test.
    method public void DecodesChunkedBody():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "5" + cCrLf + "hello" + cCrLf + "6" + cCrLf + " world" + cCrLf +
                     "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hello world", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkSizesAreHexAndExtensionsAreIgnored():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "A;name=value" + cCrLf + "0123456789" + cCrLf +
                     "1f" + cCrLf + "abcdefghijklmnopqrstuvwxyz01234" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:Equals("0123456789abcdefghijklmnopqrstuvwxyz01234", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkedBodyIsIncompleteUntilTheFinalChunk():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abc" + cCrLf).
        Assert:IsFalse(oP:IsComplete).
        FeedText(oP, "0" + cCrLf).
        Assert:IsFalse(oP:IsComplete).
        FeedText(oP, cCrLf).
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test.
    method public void ChunkedBodyFedOneByteAtATime():
        define variable oP    as ResponseParser no-undo.
        define variable cFull as character      no-undo.
        define variable i     as integer        no-undo.
        oP = new ResponseParser().
        cFull = ChunkedHead() + "4;x=y" + cCrLf + "wiki" + cCrLf + "5" + cCrLf + "pedia" + cCrLf +
                "0" + cCrLf + "X-Trailer: t" + cCrLf + cCrLf.
        do i = 1 to length(cFull):
            Assert:IsFalse(oP:IsComplete).
            FeedText(oP, substring(cFull, i, 1)).
        end.
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("wikipedia", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkedBodySplitAtEveryOffsetDecodesTheSame():
        define variable cFull as character      no-undo.
        define variable oP    as ResponseParser no-undo.
        define variable i     as integer        no-undo.
        cFull = ChunkedHead() + "5" + cCrLf + "hello" + cCrLf + "1" + cCrLf + " " + cCrLf +
                "5" + cCrLf + "world" + cCrLf + "0" + cCrLf + cCrLf.
        do i = 1 to length(cFull) - 1:
            oP = new ResponseParser().
            FeedText(oP, substring(cFull, 1, i)).
            FeedText(oP, substring(cFull, i + 1)).
            Assert:IsTrue(oP:IsComplete).
            Assert:Equals("hello world", oP:Body:AsCharacter()).
        end.
    end method.

    @Test.
    method public void TrailersAreAddedToTheHeaders():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "2" + cCrLf + "ok" + cCrLf + "0" + cCrLf +
                     "X-Checksum: abc" + cCrLf + "X-Other: 1" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("abc", oP:Headers:Get("X-Checksum")).
        Assert:Equals("1", oP:Headers:Get("X-Other")).
    end method.

    @Test.
    method public void ChunkedWinsOverContentLength():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 999" + cCrLf +
                     "Transfer-Encoding: chunked" + cCrLf + cCrLf + "2" + cCrLf + "hi" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hi", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ManyChunksAcrossManyFeedsRoundTrip():
        define variable oP    as ResponseParser no-undo.
        define variable cWire as character      no-undo.
        define variable cBody as character      no-undo.
        define variable i     as integer        no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead()).
        do i = 1 to 300:
            cWire = fill(chr(96 + (i mod 26) + 1), i mod 50 + 1).
            cBody = cBody + cWire.
            FeedText(oP, ToHex(length(cWire)) + cCrLf + cWire + cCrLf).
        end.
        FeedText(oP, "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(cBody, oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkSizeToleratesUpperCaseSurroundingSpacesAndBareLf():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + " A " + cCrLf + "0123456789" + cCrLf + "1F" + chr(10) + "abcdefghijklmnopqrstuvwxyz01234" + chr(10) +
                     "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("0123456789abcdefghijklmnopqrstuvwxyz01234", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ZeroSizeWithExtensionEndsTheBody():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "2" + cCrLf + "hi" + cCrLf + "0;done=1" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hi", oP:Body:AsCharacter()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void DigitsAfterSpacesInAChunkSizeAreAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1 2" + cCrLf + "x" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void EndlessChunkExtensionIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1;" + fill("x", 9000) + cCrLf + "x" + cCrLf).
    end method.

    @Test.
    method public void RepeatedChunkSizesMixedWithOtherSizesDecodeCorrectly():
        define variable oP   as ResponseParser no-undo.
        define variable cWire as character no-undo.
        define variable cWant as character no-undo.
        define variable i    as integer no-undo.
        define variable cSz  as character no-undo.
        oP = new ResponseParser().
        cWire = ChunkedHead().
        /* runs of equal-size chunks, then a different size, a differently-cased and extended size line, then equal again */
        do i = 1 to 12:
            cWire = cWire + "4" + cCrLf + "abcd" + cCrLf.   cWant = cWant + "abcd".
        end.
        cWire = cWire + "6" + cCrLf + "efghij" + cCrLf.      cWant = cWant + "efghij".
        do i = 1 to 5:
            cWire = cWire + "4" + cCrLf + "klmn" + cCrLf.   cWant = cWant + "klmn".
        end.
        cWire = cWire + "00A;x=1" + cCrLf + "0123456789" + cCrLf.   cWant = cWant + "0123456789".
        do i = 1 to 5:
            cWire = cWire + "A" + cCrLf + "ABCDEFGHIJ" + cCrLf.   cWant = cWant + "ABCDEFGHIJ".
        end.
        cWire = cWire + "0" + cCrLf + cCrLf.
        /* feed it in awkward pieces so some separators are cut mid-way */
        FeedText(oP, substring(cWire, 1, 100)).
        FeedText(oP, substring(cWire, 101, 7)).
        FeedText(oP, substring(cWire, 108, 33)).
        FeedText(oP, substring(cWire, 141)).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(cWant, oP:Body:AsCharacter()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void CachedSizeLineDoesNotHideACorruptSeparator():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "4" + cCrLf + "abcd" + cCrLf + "4" + cCrLf + "abcd" + cCrLf + "4" + cCrLf + "abcd" + cCrLf +
                     "4" + cCrLf + "abcd" + "X" + cCrLf + "4" + cCrLf + "abcd" + cCrLf).
    end method.

    @Test.
    method public void ChunkedBodyIsJoinedFromSegmentsInOrder():
        define variable oP    as ResponseParser no-undo.
        define variable cWire as character      no-undo.
        define variable cBody as character      no-undo.
        define variable cPart as character      no-undo.
        define variable i     as integer        no-undo.
        oP = new ResponseParser().
        oP:SegmentSize = 64.   /* tiny, so a few hundred bytes span many segments */
        FeedText(oP, ChunkedHead()).
        do i = 1 to 200:
            cPart = fill(chr(96 + (i mod 26) + 1), i mod 40 + 1).
            cBody = cBody + cPart.
            FeedText(oP, ToHex(length(cPart)) + cCrLf + cPart + cCrLf).
        end.
        FeedText(oP, "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(length(cBody), oP:Body:Size).
        Assert:Equals(cBody, oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ReadUntilCloseBodyIsJoinedFromSegments():
        define variable oP    as ResponseParser no-undo.
        define variable cBody as character      no-undo.
        define variable i     as integer        no-undo.
        oP = new ResponseParser().
        oP:SegmentSize = 50.
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + cCrLf).
        do i = 1 to 100:
            cBody = cBody + string(i, "999") + ",".
            FeedText(oP, string(i, "999") + ",").
        end.
        oP:Finish().
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(cBody, oP:Body:AsCharacter()).
    end method.

    /* ---- limits and hostile input ---- */

    @Test.
    method public void HugeKeepAliveNumbersAreIgnoredNotAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=99999999999, max=99999999999" + cCrLf +
                     "Content-Length: 2" + cCrLf + cCrLf + "ok").
        Assert:IsTrue(oP:IsComplete).
        Assert:IsTrue(oP:KeepAliveTimeoutSeconds = ?).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void HeaderBlockOverTheLimitIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        oP:MaxHeaderSize = 100.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Pad: " + fill("a", 200) + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void EndlessHeaderBytesAreRefusedBeforeTheBlockEnds():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        oP:MaxHeaderSize = 100.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Pad: " + fill("a", 60)).
        FeedText(oP, fill("a", 60)).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void ContentLengthOverTheBodyLimitIsRefusedUpFront():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        oP:MaxBodySize = 1000.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5000" + cCrLf + cCrLf).
    end method.

    @Test.
    method public void AbsurdContentLengthDoesNotAllocateItUpFront():
        define variable oP    as ResponseParser no-undo.
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 900000000000" + cCrLf + cCrLf + "some bytes").
        Assert:IsFalse(oP:IsComplete).
        Assert:IsTrue(ByteBuffer:AllocatedBytes - iBase < 20000000).
    end method.

    @Test.
    method public void LargeContentLengthBodyIsGatheredInSegmentsAndRoundTrips():
        define variable oP   as ResponseParser no-undo.
        define variable cBody as character no-undo.
        define variable i    as integer no-undo.
        oP = new ResponseParser().
        oP:PreallocLimit = 50.
        oP:SegmentSize = 16.
        do i = 1 to 40:
            cBody = cBody + string(i, "99") + "-".
        end.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: " + string(length(cBody)) + cCrLf + cCrLf).
        do i = 1 to 40:
            FeedText(oP, string(i, "99") + "-").
        end.
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(cBody, oP:Body:AsCharacter()).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void ChunkedBodyOverTheLimitIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        oP:MaxBodySize = 10.
        FeedText(oP, ChunkedHead() + "6" + cCrLf + "abcdef" + cCrLf + "6" + cCrLf + "ghijkl" + cCrLf + "0" + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void ReadUntilCloseBodyOverTheLimitIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        oP:MaxBodySize = 10.
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + cCrLf + "0123456789abcdef").
    end method.

    @Test.
    method public void TrailersThatChangeFramingOrPayloadAreNotMergedIntoHeaders():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "2" + cCrLf + "ok" + cCrLf + "0" + cCrLf +
                     "Content-Encoding: gzip" + cCrLf + "Content-Length: 99" + cCrLf + "Set-Cookie: a=b" + cCrLf +
                     "X-Checksum: abc" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:IsFalse(oP:Headers:Has("Content-Encoding")).
        Assert:IsFalse(oP:Headers:Has("Content-Length")).
        Assert:IsFalse(oP:Headers:Has("Set-Cookie")).
        Assert:Equals("abc", oP:Headers:Get("X-Checksum")).
        /* nothing is lost: every trailer is still available separately */
        Assert:Equals("gzip", oP:Trailers:Get("Content-Encoding")).
        Assert:Equals("a=b", oP:Trailers:Get("Set-Cookie")).
        Assert:Equals("abc", oP:Trailers:Get("X-Checksum")).
    end method.

    @Test.
    method public void ChunkedResponseThatAlsoHasContentLengthIsNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf +
                     "2" + cCrLf + "ok" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("ok", oP:Body:AsCharacter()).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void NonHexChunkSizeIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "zz" + cCrLf + "x" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void EmptyChunkSizeIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void AbsurdlyLongChunkSizeIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "FFFFFFFFFFFFFFFFFFFF" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void MissingCrLfAfterChunkDataIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abcXX" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishInTheMiddleOfAChunkIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "a" + cCrLf + "short").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishBeforeTheLastChunkIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abc" + cCrLf).
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void UnsupportedTransferCodingIsAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: gzip, chunked" + cCrLf + cCrLf).
    end method.

    @Test.
    method public void Http11IsKeepAliveByDefault():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void ConnectionCloseIsNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Connection: Keep-Alive, Close" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void Http10NeedsExplicitKeepAlive():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + "Connection: keep-alive" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void ReadUntilCloseIsNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + cCrLf + "abc").
        oP:Finish().
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void BytesBeyondTheResponseMakeItNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "xEXTRA").
        Assert:Equals(5, integer(oP:ExtraBytes)).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void ChunkedResponseWithTrailingGarbageIsNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1" + cCrLf + "a" + cCrLf + "0" + cCrLf + cCrLf + "JUNK").
        Assert:Equals(4, integer(oP:ExtraBytes)).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void CleanChunkedAndNoBodyResponsesAreReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1" + cCrLf + "a" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsReusable).
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 204 No Content" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void IncompleteResponseIsNotReusable():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 9" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    /* ---- reverse-proxy quirks ---- */

    @Test.
    method public void KeepAliveHintTimeoutAndMaxAreParsed():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=5, max=100" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:Equals(5, oP:KeepAliveTimeoutSeconds).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void NoKeepAliveHintMeansNoTimeout():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:KeepAliveTimeoutSeconds = ?).
    end method.

    @Test.
    method public void KeepAliveMaxOfOneMeansTheServerClosesAfterThisResponse():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=5, max=1" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void DuplicateIdenticalContentLengthIsAccepted():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + "Content-Length: 3" + cCrLf + cCrLf + "abc").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(3, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void CommaListedIdenticalContentLengthIsAccepted():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3, 3" + cCrLf + cCrLf + "abc").
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void ConflictingContentLengthsAreAnError():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + "Content-Length: 4" + cCrLf + cCrLf + "abcd").
    end method.

    @Test.
    method public void ObsoleteFoldedHeaderLinesAreJoined():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Long: first part" + cCrLf + "   second part" + cCrLf + chr(9) + "third" + cCrLf +
                     "Content-Length: 0" + cCrLf + cCrLf).
        Assert:Equals("first part second part third", oP:Headers:Get("X-Long")).
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test.
    method public void EmptyHeaderValuesAndUnusualNamesAreKept():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Empty:" + cCrLf + "X_Under_Score: 1" + cCrLf + "Via: 1.1 proxy-a, 1.1 proxy-b" + cCrLf +
                     "X-Forwarded-For: 10.0.0.1, 10.0.0.2" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:Headers:Has("X-Empty")).
        Assert:Equals("", oP:Headers:Get("X-Empty")).
        Assert:Equals("1", oP:Headers:Get("X_Under_Score")).
        Assert:Equals("1.1 proxy-a, 1.1 proxy-b", oP:Headers:Get("Via")).
        Assert:Equals("10.0.0.1, 10.0.0.2", oP:Headers:Get("X-Forwarded-For")).
    end method.

end class.
