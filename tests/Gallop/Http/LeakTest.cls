/* Leak checks. Project rule: the library must not leak anything - memptrs, socket handles or objects.
   ByteBuffer:AllocatedBytes tracks every live ByteBuffer allocation; session:first-socket tracks sockets.
   Each scenario runs in a helper method so everything it created is out of scope when we measure. */
using OpenEdge.Core.Assert.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.Client.
using Gallop.Http.Compression.Crc32.
using Gallop.Http.Compression.Inflater.
using Gallop.Http.Cookies.CookieJar.
using Gallop.Http.ProxyOptions.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Support.Bytes.
using Gallop.Http.Support.FakeTransport.
using Gallop.Http.Support.MemoryTraceWriter.
using Gallop.Http.Wire.RequestWriter.
using Gallop.Http.Wire.ResponseParser.

block-level on error undo, throw.

class Gallop.Http.LeakTest:

    define private variable cCrLf as character no-undo.
    define private variable cBase as character no-undo.

    constructor public LeakTest():
        cCrLf = chr(13) + chr(10).
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
    end constructor.

    method private void AssertNoLeak(piBaseline as int64):
        Assert:Equals(piBaseline, ByteBuffer:AllocatedBytes).
        Assert:IsFalse(valid-handle(session:first-socket)).
    end method.

    /* ---- ByteBuffer ---- */

    @Test.
    method public void BufferIsFreedWhenDeleted():
        define variable iBase as int64      no-undo.
        define variable oBuf  as ByteBuffer no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        oBuf = new ByteBuffer(1000).
        Assert:IsTrue(ByteBuffer:AllocatedBytes > iBase).
        delete object oBuf.
        AssertNoLeak(iBase).
    end method.

    method private void BufferWorkout():
        define variable oBuf  as ByteBuffer no-undo.
        define variable oCopy as ByteBuffer no-undo.
        define variable mData as memptr     no-undo.
        define variable lcOut as longchar   no-undo.
        define variable i     as integer    no-undo.
        oBuf = new ByteBuffer(4).
        mData = Bytes:Of("0123456789").
        do i = 1 to 50:
            oBuf:Append(mData, 1, 10).      /* forces repeated growth */
        end.
        set-size(mData) = 0.
        oCopy = new ByteBuffer().
        oCopy:AppendBuffer(oBuf).
        oCopy:AppendLongchar("héllo", "utf-8").
        lcOut = oCopy:AsLongchar("utf-8").
        oBuf:SaveTo(session:temp-directory + "/gallop-leak.bin").
        os-delete value(session:temp-directory + "/gallop-leak.bin").
    end method.

    @Test.
    method public void BufferIsFreedWhenItGoesOutOfScope():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        BufferWorkout().
        AssertNoLeak(iBase).
    end method.

    /* ---- parser / writer ---- */

    method private void ParseWorkout():
        define variable oP     as ResponseParser no-undo.
        define variable mData  as memptr         no-undo.
        define variable cWire  as character      no-undo.
        define variable i      as integer        no-undo.
        define variable cBad   as character      no-undo extent 7.

        cBad[1] = "garbage" + cCrLf + cCrLf.
        cBad[2] = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: x" + cCrLf + cCrLf.
        cBad[3] = "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: gzip, chunked" + cCrLf + cCrLf.
        cBad[4] = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 100" + cCrLf + cCrLf + "short".
        cBad[5] = "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + "zz" + cCrLf.
        cBad[6] = "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + "5" + cCrLf + "hel".
        cBad[7] = "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + "3" + cCrLf + "abcXX" + cCrLf.

        do i = 1 to 50:
            /* good, byte at a time */
            oP = new ResponseParser().
            cWire = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 20" + cCrLf + cCrLf + "01234567890123456789".
            do while not oP:IsComplete:
                mData = Bytes:Of(substring(cWire, 1, 1)).
                cWire = substring(cWire, 2).
                oP:Feed(mData, 1).
                set-size(mData) = 0.
            end.
            oP = new ResponseParser().
            mData = Bytes:Of("HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf +
                             "5;x=1" + cCrLf + "hello" + cCrLf + "0" + cCrLf + "T: v" + cCrLf + cCrLf).
            oP:Feed(mData, get-size(mData)).
            set-size(mData) = 0.
            /* each failure mode */
            do on error undo, leave:
                oP = new ResponseParser().
                mData = Bytes:Of(cBad[(i mod 7) + 1]).
                oP:Feed(mData, get-size(mData)).
                oP:Finish().
                catch e as Progress.Lang.Error:
                    /* expected */
                end catch.
                finally:
                    set-size(mData) = 0.
                end finally.
            end.
        end.
    end method.

    @Test.
    method public void ParserDoesNotLeakOnSuccessOrFailure():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        ParseWorkout().
        AssertNoLeak(iBase).
    end method.

    method private void WriteWorkout():
        define variable oBuf as ByteBuffer no-undo.
        define variable i    as integer    no-undo.
        do i = 1 to 50:
            oBuf = RequestWriter:Write(RequestBuilder:Post("http://example.com/x"):Body("body " + string(i), "text/plain"):Build()).
            do on error undo, leave:
                RequestWriter:Write(RequestBuilder:Get("http://example.com/"):Header("X", "a" + chr(10)):Build()).
                catch e as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
        end.
    end method.

    @Test.
    method public void SegmentedBodiesLeakNothingOnSuccessOrFailure():
        define variable iBase as int64 no-undo.
        define variable oP    as ResponseParser no-undo.
        define variable i     as integer no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        do i = 1 to 20:
            /* complete chunked body over many segments */
            oP = new ResponseParser().
            oP:SegmentSize = 32.
            FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf).
            FeedWire(oP, fill("5" + cCrLf + "hello" + cCrLf, 40) + "0" + cCrLf + cCrLf).
            /* read-until-close, closed cleanly */
            oP = new ResponseParser().
            oP:SegmentSize = 32.
            FeedWire(oP, "HTTP/1.0 200 OK" + cCrLf + cCrLf + fill("0123456789", 20)).
            oP:Finish().
            /* chunked body cut off mid-way, and one with a corrupt separator */
            do on error undo, leave:
                oP = new ResponseParser().
                oP:SegmentSize = 32.
                FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + fill("5" + cCrLf + "hello" + cCrLf, 30)).
                oP:Finish().
                catch e1 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            do on error undo, leave:
                oP = new ResponseParser().
                oP:SegmentSize = 32.
                FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "Transfer-Encoding: chunked" + cCrLf + cCrLf + fill("5" + cCrLf + "hello" + cCrLf, 30) + "5" + cCrLf + "helloXX").
                catch e2 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            /* hostile sizes: refused up front, and a lying Content-Length that is gathered in segments then abandoned */
            do on error undo, leave:
                oP = new ResponseParser().
                oP:MaxBodySize = 100.
                FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5000" + cCrLf + cCrLf).
                catch e3 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            do on error undo, leave:
                oP = new ResponseParser().
                oP:MaxHeaderSize = 50.
                FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "X-Pad: " + fill("a", 100) + cCrLf + cCrLf).
                catch e4 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            oP = new ResponseParser().
            oP:PreallocLimit = 10.
            oP:SegmentSize = 16.
            FeedWire(oP, "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 900000000000" + cCrLf + cCrLf + fill("x", 100)).
        end.
        oP = ?.
        AssertNoLeak(iBase).
    end method.

    method private void FeedWire(poParser as ResponseParser, pcWire as character):
        define variable mData as memptr no-undo.
        mData = Bytes:Of(pcWire).
        do on error undo, throw:
            poParser:Feed(mData, get-size(mData)).
            finally:
                set-size(mData) = 0.
            end finally.
        end.
    end method.

    @Test.
    method public void WriterDoesNotLeak():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        WriteWorkout().
        AssertNoLeak(iBase).
    end method.

    /* ---- client over the fake transport ---- */

    method private void ClientWorkout(poFake as FakeTransport, pcResponse as character):
        define variable oResp as Response no-undo.
        poFake:Enqueue(pcResponse).
        do on error undo, leave:
            oResp = new Client(poFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e as Progress.Lang.Error:
                /* expected for the failure cases */
            end catch.
        end.
    end method.

    @Test.
    method public void ClientClosesTransportAndFreesBuffersOnEveryPath():
        define variable iBase  as int64         no-undo.
        define variable oFake  as FakeTransport no-undo.
        define variable cCases as character     no-undo extent 4.
        define variable i      as integer       no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        cCases[1] = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello".
        cCases[2] = "HTTP/1.0 200 OK" + cCrLf + cCrLf + "until close".
        cCases[3] = "HTTP/1.1 200 OK" + cCrLf + "Content-Length: 50" + cCrLf + cCrLf + "truncated".
        cCases[4] = "total garbage" + cCrLf + cCrLf.
        do i = 1 to 40:
            oFake = new FakeTransport().
            ClientWorkout(oFake, cCases[(i mod 4) + 1]).
            Assert:Equals(1, oFake:CloseCount).
            Assert:IsFalse(oFake:IsOpen).
        end.
        oFake = ?.
        AssertNoLeak(iBase).
    end method.

    /* ---- client over the real socket ---- */

    method private integer CountSockets():
        define variable hSock as handle  no-undo.
        define variable iCount    as integer no-undo.
        hSock = session:first-socket.
        do while valid-handle(hSock):
            iCount = iCount + 1.
            hSock = hSock:next-sibling.
        end.
        return iCount.
    end method.

    @Test.
    method public void PooledSocketsStayBoundedAndCloseReleasesThem():
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        define variable i       as integer  no-undo.
        oClient = new Client().
        oClient:Pool:MaxIdlePerHost = 1.
        do i = 1 to 20:
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()).
            Assert:IsTrue(CountSockets() <= 1).
        end.
        Assert:Equals(1, CountSockets()).         /* one idle keep-alive connection */
        oClient:Close().
        Assert:Equals(0, CountSockets()).
        Assert:Equals(0, oClient:Pool:IdleCount).
    end method.

    method private void TimeoutWorkout():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:ReadTimeout = 4.
        do on error undo, leave:
            oClient:Execute(RequestBuilder:Get(cBase + "/slow/6000"):Build()).
            catch e as Progress.Lang.Error:
                /* expected: TimeoutError */
            end catch.
        end.
        Assert:Equals(0, CountSockets()).       /* the timed-out connection was closed, not pooled */
    end method.

    @Test.
    method public void TimedOutRequestsReleaseTheirSocket():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        TimeoutWorkout().
        AssertNoLeak(iBase).
    end method.

    method private void CookieWorkout():
        define variable oClient as Client no-undo.
        define variable i       as integer no-undo.
        oClient = new Client().
        oClient:Cookies = new CookieJar().
        oClient:Cookies:MaxCookies = 10.
        oClient:DefaultHeaders:Set("X-Test", "1").
        do i = 1 to 40:
            oClient:Execute(RequestBuilder:Get(cBase + "/cookie/set/c" + string(i) + "=value"):Build()).
            Assert:IsTrue(oClient:Cookies:Count <= 10).      /* the jar stays bounded */
        end.
        Assert:Equals(10, oClient:Cookies:Count).
        oClient:Cookies:Clear().
        Assert:Equals(0, oClient:Cookies:Count).
    end method.

    @Test.
    method public void CookieJarStaysBoundedAndLeaksNothing():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        CookieWorkout().
        AssertNoLeak(iBase).
    end method.

    @Test.
    method public void ExpiredIdleSocketsAreClosedAndNotAccumulated():
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        define variable i       as integer  no-undo.
        oClient = new Client().
        oClient:Pool:IdleTimeoutMs = 0.     /* nothing is ever reused */
        do i = 1 to 10:
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()).
        end.
        Assert:IsTrue(CountSockets() <= 1).
        oClient:Close().
        Assert:Equals(0, CountSockets()).
    end method.


    method private void RealWorkout():
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        define variable i       as integer  no-undo.
        oClient = new Client().
        do i = 1 to 15:
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/bytes/200000"):Build()).
            Assert:Equals(200000, integer(oResp:Body:Size)).
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/close-delimited"):Build()).
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/chunked/150000"):Build()).
            Assert:Equals(150000, integer(oResp:Body:Size)).
            oResp = oClient:Execute(RequestBuilder:Post(cBase + "/echo"):Body("x", "text/plain"):Build()).
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/redirect/4"):Build()).
            oResp = oClient:Execute(RequestBuilder:Post(cBase + "/r/307?to=%2Fecho"):Body("d", "text/plain"):Build()).
            oClient:MaxRedirects = 2.
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get(cBase + "/redirect-loop"):Build()).    /* gives up */
                catch e2 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            oClient:MaxRedirects = 10.
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/drop-after"):Build()).   /* pooled conn dies */
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()).  /* retried fresh */
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/close-after"):Build()).  /* not pooled */
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get("http://127.0.0.1:1/"):Build()).   /* refused */
                catch e as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
        end.
    end method.

    @Test.
    method public void RealSocketClientLeaksNeitherSocketsNorBuffers():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        RealWorkout().
        AssertNoLeak(iBase).
    end method.

    /* ---- TLS: success, every failure kind, close, and abandoned pooled connections ---- */

    method private void TlsWorkout():
        define variable oClient as Client no-undo.
        define variable oResp   as Response no-undo.
        define variable i       as integer  no-undo.
        define variable iPort   as integer  no-undo.
        define variable cHost   as character no-undo.
        cHost = os-getenv("GALLOP_TLS_HOST").
        if cHost = ? or cHost = "" then cHost = "localhost".
        do i = 1 to 5:
            oClient = new Client().
            oResp = oClient:Execute(RequestBuilder:Get(substitute("https://&1:8443/hello", cHost)):Build()).
            oResp = oClient:Execute(RequestBuilder:Get(substitute("https://&1:8443/bytes/100000", cHost)):Build()).
            Assert:Equals(100000, integer(oResp:Body:Size)).
            /* each failure kind: expired, wrong host, self-signed, legacy-only, plain port, bad option */
            do iPort = 8446 to 8449:
                do on error undo, leave:
                    oClient:Execute(RequestBuilder:Get(substitute("https://&1:&2/hello", cHost, iPort)):Build()).
                    catch e1 as Progress.Lang.Error:
                        /* expected */
                    end catch.
                end.
            end.
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get(replace(cBase, "http://", "https://") + "/hello"):Build()).
                catch e2 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            oClient:Tls:Protocols = "TLSv1.0".
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get(substitute("https://&1:8443/hello", cHost)):Build()).
                catch e3 as Progress.Lang.Error:
                    /* expected: configuration error */
                end catch.
            end.
            /* a client abandoned with a pooled TLS connection must release it */
            oClient:Tls:Protocols = "".
            oResp = oClient:Execute(RequestBuilder:Get(substitute("https://&1:8443/hello", cHost)):Build()).
        end.
    end method.

    @Test.
    method public void TlsSuccessAndEveryFailurePathLeakNothing():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        TlsWorkout().
        AssertNoLeak(iBase).
    end method.

    /* ---- bodies, multipart streaming and proxies ---- */

    method private void BodyProxyWorkout():
        define variable oClient as Client         no-undo.
        define variable oResp   as Response       no-undo.
        define variable oMp     as MultipartBody  no-undo.
        define variable i       as integer        no-undo.
        define variable cPath   as character      no-undo.
        cPath = session:temp-directory + "gallop-leak.bin".
        output to value(cPath).
        do i = 1 to 50:
            put unformatted fill("x", 1000).
        end.
        output close.
        do i = 1 to 8:
            oClient = new Client().
            oClient:ConnectTimeout = 500.
            oMp = new MultipartBody().
            oMp:AddField("a", "b").
            oMp:AddFile("f", cPath).
            oResp = oClient:Execute(RequestBuilder:Post(cBase + "/digest"):Multipart(oMp):Build()).
            oResp = oClient:Execute(RequestBuilder:Put(cBase + "/digest"):File(cPath, "application/octet-stream"):Build()).
            oClient:Proxy = new ProxyOptions("127.0.0.1", 8888).
            oResp = oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()).
            oClient:Proxy = new ProxyOptions("127.0.0.1", 1).               /* proxy down */
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()).
                catch e1 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get("https://localhost:8443/hello"):Build()).   /* refused: https via proxy */
                catch e2 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            oClient:Proxy = ?.
            do on error undo, leave:                                         /* missing upload file */
                oClient:Execute(RequestBuilder:Put(cBase + "/digest"):File(cPath + ".missing", "text/plain"):Build()).
                catch e3 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
        end.
        os-delete value(cPath).
    end method.

    @Test.
    method public void StreamedBodiesAndProxiesLeakNothing():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        BodyProxyWorkout().
        AssertNoLeak(iBase).
    end method.

    /* ---- decompression ---- */

    method private void InflateWorkout():
        define variable oInf  as Inflater   no-undo.
        define variable oOut  as ByteBuffer no-undo.
        define variable oFake as FakeTransport no-undo.
        define variable oResp as Response   no-undo.
        define variable cGz   as character  no-undo.
        define variable cBad  as character  no-undo.
        define variable i     as integer    no-undo.
        cGz  = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F6D253381D000000".
        cBad = "1F8B08000000000002FFCB48CDC9C957C8C04E0200F7D253381D000000".
        oInf = new Inflater().
        do i = 1 to 3:
            oOut = oInf:Gunzip(Bytes:BufferFromHex(cGz)).                 /* success */
            oInf:MaxOutput = 10.
            do on error undo, leave:                                       /* size limit */
                oInf:Gunzip(Bytes:BufferFromHex(cGz)).
                catch e1 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            oInf:MaxOutput = 536870912.
            do on error undo, leave:                                       /* bad checksum */
                oInf:Gunzip(Bytes:BufferFromHex(cBad)).
                catch e2 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
            do on error undo, leave:                                       /* not gzip at all */
                oInf:Zlib(Bytes:BufferFromHex(cGz)).
                catch e3 as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
        end.
        delete object oInf.

        /* through the client: decoded, corrupt, and over the limit */
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: gzip" + cCrLf + "Content-Length: " + string(length(cGz) / 2) + cCrLf + cCrLf).
        oFake:EnqueueHex(cGz).
        oResp = new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
        oFake = new FakeTransport().
        oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Encoding: gzip" + cCrLf + "Content-Length: " + string(length(cBad) / 2) + cCrLf + cCrLf).
        oFake:EnqueueHex(cBad).
        do on error undo, leave:
            new Client(oFake):Execute(RequestBuilder:Get("http://example.com/"):Build()).
            catch e4 as Progress.Lang.Error:
                /* expected */
            end catch.
        end.
    end method.

    @Test.
    method public void DecompressionLeaksNothingOnSuccessOrFailure():
        define variable iBase as int64 no-undo.
        Crc32:ReleaseTables().                    /* the shared checksum tables are an explicit session cache */
        iBase = ByteBuffer:AllocatedBytes.
        InflateWorkout().
        Assert:IsTrue(Crc32:TablesBuilt()).
        Assert:Equals(iBase + 66560, ByteBuffer:AllocatedBytes).   /* only the tables remain */
        Crc32:ReleaseTables().
        AssertNoLeak(iBase).
    end method.

    /* ---- tracing ---- */

    method private void TraceWorkout():
        define variable oFake   as FakeTransport no-undo.
        define variable oClient as Client        no-undo.
        define variable i       as integer       no-undo.
        do i = 1 to 10:
            oFake = new FakeTransport().
            oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Type: text/plain" + cCrLf + "Content-Length: 5" + cCrLf + cCrLf + "hello").
            oClient = new Client(oFake).
            oClient:Trace = new MemoryTraceWriter().
            oClient:TraceBodies = true.
            oClient:Execute(RequestBuilder:Post("http://example.com/"):Body("payload", "text/plain"):Build()).
            oClient:Close().
            oFake = new FakeTransport().
            oFake:Enqueue("HTTP/1.1 200 OK" + cCrLf + "Content-Length: 50" + cCrLf + cCrLf + "short").      /* failure path */
            oClient = new Client(oFake).
            oClient:Trace = new MemoryTraceWriter().
            oClient:TraceBodies = true.
            do on error undo, leave:
                oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
                catch e as Progress.Lang.Error:
                    /* expected */
                end catch.
            end.
        end.
    end method.

    @Test.
    method public void TracingLeaksNothingOnSuccessOrFailure():
        define variable iBase as int64 no-undo.
        iBase = ByteBuffer:AllocatedBytes.
        TraceWorkout().
        AssertNoLeak(iBase).
    end method.

end class.
