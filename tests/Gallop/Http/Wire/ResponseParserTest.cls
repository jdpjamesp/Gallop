using OpenEdge.Core.Assert.
using Gallop.Http.Wire.ResponseParser.
using Gallop.Http.Support.Bytes.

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

    @Test(expected="Gallop.Http.Errors.ProtocolError").
    method public void ChunkedIsNotYetSupported():
        define variable oP as ResponseParser no-undo.
        oP = new ResponseParser().
        FeedText(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf).
    end method.

end class.
