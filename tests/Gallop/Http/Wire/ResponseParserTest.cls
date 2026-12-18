using OpenEdge.Core.Assert.
using Gallop.Http.Wire.ResponseParser.
using Gallop.Http.Support.Bytes.
using Gallop.Http.ByteBuffer.

block-level on error undo, throw.

class Gallop.Http.Wire.ResponseParserTest:

    var private character cCrLf.

    constructor public ResponseParserTest():
        cCrLf = chr(13) + chr(10).
    end constructor.

    method private void FeedText(poParser as ResponseParser, pcData as character):
        var memptr mData.
        mData = Bytes:Of(pcData).
        poParser:Feed(mData, get-size(mData)).
        set-size(mData) = 0.
    end method.

    @Test.
    method public void ParsesStatusLineAndHeaders():
        var ResponseParser oP = new ResponseParser().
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hello", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ReadsBodyWhenFedOneByteAtATime():
        var ResponseParser oP = new ResponseParser().
        var character cFull.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 10" + cCrLf + cCrLf + "12345").
        Assert:IsFalse(oP:IsComplete).
        Assert:IsTrue(oP:IsHeadersComplete).
        FeedText(oP, "67890").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("1234567890", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void IgnoresBytesBeyondContentLength():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + cCrLf + "abcEXTRA").
        Assert:Equals("abc", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void NoBodyFor204EvenWithoutContentLength():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 204 No Content" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(0, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void HeadResponseHasNoBodyDespiteContentLength():
        var ResponseParser oP = new ResponseParser(true).
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1000" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(0, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void SkipsInterim100Continue():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 100 Continue" + cCrLf + cCrLf +
                     "HTTP/1.1 201 Created" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf + "ok").
        Assert:Equals(201, oP:StatusCode).
        Assert:Equals("ok", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void WithoutLengthBodyRunsUntilFinish():
        var ResponseParser oP = new ResponseParser().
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 10" + cCrLf + cCrLf + "short").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishBeforeHeadersCompleteIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Le").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void MalformedStatusLineIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "NOT-HTTP garbage" + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void NonNumericContentLengthIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: abc" + cCrLf + cCrLf).
    end method.

    method private character ToHex(piValue as integer):
        var character cHex.
        var integer iVal.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "5" + cCrLf + "hello" + cCrLf + "6" + cCrLf + " world" + cCrLf +
                     "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hello world", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkSizesAreHexAndExtensionsAreIgnored():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "A;name=value" + cCrLf + "0123456789" + cCrLf +
                     "1f" + cCrLf + "abcdefghijklmnopqrstuvwxyz01234" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:Equals("0123456789abcdefghijklmnopqrstuvwxyz01234", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ChunkedBodyIsIncompleteUntilTheFinalChunk():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abc" + cCrLf).
        Assert:IsFalse(oP:IsComplete).
        FeedText(oP, "0" + cCrLf).
        Assert:IsFalse(oP:IsComplete).
        FeedText(oP, cCrLf).
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test.
    method public void ChunkedBodyFedOneByteAtATime():
        var ResponseParser oP = new ResponseParser().
        var character cFull.
        var integer i.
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
        var character cFull.
        var ResponseParser oP.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "2" + cCrLf + "ok" + cCrLf + "0" + cCrLf +
                     "X-Checksum: abc" + cCrLf + "X-Other: 1" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("abc", oP:Headers:Get("X-Checksum")).
        Assert:Equals("1", oP:Headers:Get("X-Other")).
    end method.

    @Test.
    method public void ChunkedWinsOverContentLength():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 999" + cCrLf +
                     "Transfer-Encoding: chunked" + cCrLf + cCrLf + "2" + cCrLf + "hi" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hi", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ManyChunksAcrossManyFeedsRoundTrip():
        var ResponseParser oP = new ResponseParser().
        var character cBody.
        var character cWire.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + " A " + cCrLf + "0123456789" + cCrLf + "1F" + chr(10) + "abcdefghijklmnopqrstuvwxyz01234" + chr(10) +
                     "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("0123456789abcdefghijklmnopqrstuvwxyz01234", oP:Body:AsCharacter()).
    end method.

    @Test.
    method public void ZeroSizeWithExtensionEndsTheBody():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "2" + cCrLf + "hi" + cCrLf + "0;done=1" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("hi", oP:Body:AsCharacter()).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void DigitsAfterSpacesInAChunkSizeAreAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1 2" + cCrLf + "x" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void EndlessChunkExtensionIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1;" + fill("x", 9000) + cCrLf + "x" + cCrLf).
    end method.

    @Test.
    method public void RepeatedChunkSizesMixedWithOtherSizesDecodeCorrectly():
        var ResponseParser oP = new ResponseParser().
        var character cWire.
        var character cWant.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "4" + cCrLf + "abcd" + cCrLf + "4" + cCrLf + "abcd" + cCrLf + "4" + cCrLf + "abcd" + cCrLf +
                     "4" + cCrLf + "abcd" + "X" + cCrLf + "4" + cCrLf + "abcd" + cCrLf).
    end method.

    @Test.
    method public void ChunkedBodyIsJoinedFromSegmentsInOrder():
        var ResponseParser oP = new ResponseParser().
        var character cBody.
        var character cPart.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        var character cBody.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=99999999999, max=99999999999" + cCrLf +
                     "Content-Length: 2" + cCrLf + cCrLf + "ok").
        Assert:IsTrue(oP:IsComplete).
        Assert:IsTrue(oP:KeepAliveTimeoutSeconds = ?).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void HeaderBlockOverTheLimitIsAnError():
        var ResponseParser oP = new ResponseParser().
        oP:MaxHeaderSize = 100.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Pad: " + fill("a", 200) + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void EndlessHeaderBytesAreRefusedBeforeTheBlockEnds():
        var ResponseParser oP = new ResponseParser().
        oP:MaxHeaderSize = 100.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Pad: " + fill("a", 60)).
        FeedText(oP, fill("a", 60)).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void ContentLengthOverTheBodyLimitIsRefusedUpFront():
        var ResponseParser oP = new ResponseParser().
        oP:MaxBodySize = 1000.
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5000" + cCrLf + cCrLf).
    end method.

    @Test.
    method public void AbsurdContentLengthDoesNotAllocateItUpFront():
        var ResponseParser oP.
        var int64 iBase.
        iBase = ByteBuffer:AllocatedBytes.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 900000000000" + cCrLf + cCrLf + "some bytes").
        Assert:IsFalse(oP:IsComplete).
        Assert:IsTrue(ByteBuffer:AllocatedBytes - iBase < 20000000).
    end method.

    @Test.
    method public void LargeContentLengthBodyIsGatheredInSegmentsAndRoundTrips():
        var ResponseParser oP = new ResponseParser().
        var character cBody.
        var integer i.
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
        var ResponseParser oP = new ResponseParser().
        oP:MaxBodySize = 10.
        FeedText(oP, ChunkedHead() + "6" + cCrLf + "abcdef" + cCrLf + "6" + cCrLf + "ghijkl" + cCrLf + "0" + cCrLf + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ResponseTooLargeError").
    method public void ReadUntilCloseBodyOverTheLimitIsAnError():
        var ResponseParser oP = new ResponseParser().
        oP:MaxBodySize = 10.
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + cCrLf + "0123456789abcdef").
    end method.

    @Test.
    method public void TrailersThatChangeFramingOrPayloadAreNotMergedIntoHeaders():
        var ResponseParser oP = new ResponseParser().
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
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + "Content-Length: 2" + cCrLf + cCrLf +
                     "2" + cCrLf + "ok" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals("ok", oP:Body:AsCharacter()).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void NonHexChunkSizeIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "zz" + cCrLf + "x" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void EmptyChunkSizeIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void AbsurdlyLongChunkSizeIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "FFFFFFFFFFFFFFFFFFFF" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void MissingCrLfAfterChunkDataIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abcXX" + cCrLf).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishInTheMiddleOfAChunkIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "a" + cCrLf + "short").
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void FinishBeforeTheLastChunkIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "3" + cCrLf + "abc" + cCrLf).
        oP:Finish().
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void UnsupportedTransferCodingIsAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: gzip, chunked" + cCrLf + cCrLf).
    end method.

    @Test.
    method public void Http11IsKeepAliveByDefault():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void ConnectionCloseIsNotReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Connection: Keep-Alive, Close" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void Http10NeedsExplicitKeepAlive():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.0 200 OK" + cCrLf + "Connection: keep-alive" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void ReadUntilCloseIsNotReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + cCrLf + "abc").
        oP:Finish().
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void BytesBeyondTheResponseMakeItNotReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "xEXTRA").
        Assert:Equals(5, integer(oP:ExtraBytes)).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void ChunkedResponseWithTrailingGarbageIsNotReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1" + cCrLf + "a" + cCrLf + "0" + cCrLf + cCrLf + "JUNK").
        Assert:Equals(4, integer(oP:ExtraBytes)).
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void CleanChunkedAndNoBodyResponsesAreReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, ChunkedHead() + "1" + cCrLf + "a" + cCrLf + "0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsReusable).
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 204 No Content" + cCrLf + cCrLf).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void IncompleteResponseIsNotReusable():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 9" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    /* ---- reverse-proxy quirks ---- */

    @Test.
    method public void KeepAliveHintTimeoutAndMaxAreParsed():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=5, max=100" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:Equals(5, oP:KeepAliveTimeoutSeconds).
        Assert:IsTrue(oP:IsReusable).
    end method.

    @Test.
    method public void NoKeepAliveHintMeansNoTimeout():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsTrue(oP:KeepAliveTimeoutSeconds = ?).
    end method.

    @Test.
    method public void KeepAliveMaxOfOneMeansTheServerClosesAfterThisResponse():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Keep-Alive: timeout=5, max=1" + cCrLf + "Content-Length: 1" + cCrLf + cCrLf + "x").
        Assert:IsFalse(oP:IsReusable).
    end method.

    @Test.
    method public void DuplicateIdenticalContentLengthIsAccepted():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + "Content-Length: 3" + cCrLf + cCrLf + "abc").
        Assert:IsTrue(oP:IsComplete).
        Assert:Equals(3, integer(oP:Body:Size)).
    end method.

    @Test.
    method public void CommaListedIdenticalContentLengthIsAccepted():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3, 3" + cCrLf + cCrLf + "abc").
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void ConflictingContentLengthsAreAnError():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 3" + cCrLf + "Content-Length: 4" + cCrLf + cCrLf + "abcd").
    end method.

    @Test.
    method public void ObsoleteFoldedHeaderLinesAreJoined():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Long: first part" + cCrLf + "   second part" + cCrLf + chr(9) + "third" + cCrLf +
                     "Content-Length: 0" + cCrLf + cCrLf).
        Assert:Equals("first part second part third", oP:Headers:Get("X-Long")).
        Assert:IsTrue(oP:IsComplete).
    end method.

    @Test.
    method public void EmptyHeaderValuesAndUnusualNamesAreKept():
        var ResponseParser oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Empty:" + cCrLf + "X_Under_Score: 1" + cCrLf + "Via: 1.1 proxy-a, 1.1 proxy-b" + cCrLf +
                     "X-Forwarded-For: 10.0.0.1, 10.0.0.2" + cCrLf + "Content-Length: 0" + cCrLf + cCrLf).
        Assert:IsTrue(oP:Headers:Has("X-Empty")).
        Assert:Equals("", oP:Headers:Get("X-Empty")).
        Assert:Equals("1", oP:Headers:Get("X_Under_Score")).
        Assert:Equals("1.1 proxy-a, 1.1 proxy-b", oP:Headers:Get("Via")).
        Assert:Equals("10.0.0.1, 10.0.0.2", oP:Headers:Get("X-Forwarded-For")).
    end method.

end class.
