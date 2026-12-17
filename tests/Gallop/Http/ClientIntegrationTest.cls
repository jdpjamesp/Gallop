/* Runs the real SocketTransport against tests/server/server.py (started by build/test.sh). */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.Cookies.CookieJar.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.ClientIntegrationTest:

    define private variable cBase as character no-undo.

    constructor public ClientIntegrationTest():
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
    end constructor.

    method private Response Send(poBuilder as RequestBuilder):
        return new Client():Execute(poBuilder:Build()).
    end method.

    @Test.
    method public void GetReturnsBody():
        define variable oResp as Response no-undo.
        oResp = Send(RequestBuilder:Get(cBase + "/hello")).
        Assert:Equals(200, oResp:StatusCode).
        Assert:Equals("OK", oResp:ReasonPhrase).
        Assert:Equals("hello", oResp:AsText()).
    end method.

    @Test.
    method public void PostSendsBodyAndHeaders():
        define variable oResp as Response   no-undo.
        define variable oJson as JsonObject no-undo.
        oResp = Send(RequestBuilder:Post(cBase + "/echo?a=1")
                        :Header("X-Gallop", "yes")
                        :Body('~{"k":"v"~}', "application/json")).
        oJson = cast(oResp:AsJson(), JsonObject).
        Assert:Equals("POST", oJson:GetCharacter("method")).
        Assert:Equals("/echo?a=1", oJson:GetCharacter("path")).
        Assert:Equals('~{"k":"v"~}', oJson:GetCharacter("body")).
        Assert:Equals("yes", oJson:GetJsonObject("headers"):GetCharacter("X-Gallop")).
        Assert:Equals("application/json", oJson:GetJsonObject("headers"):GetCharacter("Content-Type")).
    end method.

    @Test.
    method public void AllVerbsRoundTrip():
        define variable cVerb as character no-undo extent 4 initial ["PUT", "PATCH", "DELETE", "OPTIONS"].
        define variable oReq  as RequestBuilder no-undo.
        define variable i     as integer no-undo.
        do i = 1 to 4:
            case cVerb[i]:
                when "PUT"     then oReq = RequestBuilder:Put(cBase + "/echo").
                when "PATCH"   then oReq = RequestBuilder:Patch(cBase + "/echo").
                when "DELETE"  then oReq = RequestBuilder:Delete(cBase + "/echo").
                when "OPTIONS" then oReq = RequestBuilder:Options(cBase + "/echo").
            end case.
            Assert:Equals(cVerb[i],
                          cast(Send(oReq):AsJson(), JsonObject):GetCharacter("method")).
        end.
    end method.

    @Test.
    method public void ErrorStatusesAreResponses():
        Assert:Equals(404, Send(RequestBuilder:Get(cBase + "/status/404")):StatusCode).
        Assert:Equals(500, Send(RequestBuilder:Get(cBase + "/status/500")):StatusCode).
        Assert:Equals(204, Send(RequestBuilder:Get(cBase + "/status/204")):StatusCode).
    end method.

    @Test.
    method public void HeadHasNoBody():
        define variable oResp as Response no-undo.
        oResp = Send(RequestBuilder:Head(cBase + "/hello")).
        Assert:Equals(200, oResp:StatusCode).
        Assert:Equals("5", oResp:Headers:Get("Content-Length")).
        Assert:Equals(0, integer(oResp:Body:Size)).
    end method.

    @Test.
    method public void ReadsBodyWithoutContentLengthUntilClose():
        Assert:Equals("until the socket closes",
                      Send(RequestBuilder:Get(cBase + "/close-delimited")):AsText()).
    end method.

    @Test.
    method public void DecodesUtf8Body():
        define variable oResp as Response no-undo.
        oResp = Send(RequestBuilder:Get(cBase + "/unicode")).
        Assert:Equals(11, length(oResp:AsText(), "CHARACTER")).
        Assert:Equals(13, integer(oResp:Body:Size)).
    end method.

    @Test.
    method public void ReceivesLargeBodyIntact():
        define variable oResp as Response no-undo.
        oResp = Send(RequestBuilder:Get(cBase + "/bytes/5000000")).
        Assert:Equals(5000000, integer(oResp:Body:Size)).
    end method.

    @Test.
    method public void DecodesChunkedBodyWithExtensionsAndTrailers():
        define variable oResp as Response no-undo.
        oResp = Send(RequestBuilder:Get(cBase + "/chunked/100000")).
        Assert:Equals(100000, integer(oResp:Body:Size)).
        /* body is the bytes 0..255 repeated: 390 full cycles (32640 each) + bytes 0..159 (12720) */
        Assert:Equals("12742320", oResp:Headers:Get("X-Checksum")).
    end method.

    @Test.
    method public void KeepAliveReusesOneTcpConnection():
        define variable oClient as Client no-undo.
        define variable cFirst  as character no-undo.
        oClient = new Client().
        cFirst = oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText().
        /* mixed framings and verbs over the same connection */
        Assert:Equals(200000, integer(oClient:Execute(RequestBuilder:Get(cBase + "/bytes/200000"):Build()):Body:Size)).
        Assert:Equals(70000, integer(oClient:Execute(RequestBuilder:Get(cBase + "/chunked/70000"):Build()):Body:Size)).
        Assert:Equals(204, oClient:Execute(RequestBuilder:Get(cBase + "/status/204"):Build()):StatusCode).
        Assert:Equals("5", oClient:Execute(RequestBuilder:Head(cBase + "/hello"):Build()):Headers:Get("Content-Length")).
        Assert:Equals("x", CAST(oClient:Execute(RequestBuilder:Post(cBase + "/echo"):Body("x", "text/plain"):Build()):AsJson(), JsonObject):GetCharacter("body")).
        Assert:Equals(cFirst, oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test.
    method public void WithoutKeepAliveEveryRequestUsesANewConnection():
        define variable oClient as Client no-undo.
        define variable cFirst  as character no-undo.
        oClient = new Client().
        oClient:KeepAlive = false.
        cFirst = oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText().
        Assert:IsTrue(cFirst <> oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText()).
    end method.

    @Test.
    method public void ServerSideConnectionCloseIsHonoured():
        define variable oClient as Client no-undo.
        define variable cFirst  as character no-undo.
        oClient = new Client().
        cFirst = oClient:Execute(RequestBuilder:Get(cBase + "/close-after"):Build()):AsText().
        Assert:IsTrue(cFirst <> oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test.
    method public void DroppedIdleConnectionIsRetriedTransparently():
        define variable oClient as Client no-undo.
        define variable cFirst  as character no-undo.
        oClient = new Client().
        cFirst = oClient:Execute(RequestBuilder:Get(cBase + "/drop-after"):Build()):AsText().
        /* the pooled connection is dead; GET must succeed on a new one */
        Assert:IsTrue(cFirst <> oClient:Execute(RequestBuilder:Get(cBase + "/client-port"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test.
    method public void FollowsARedirectChainOnOneConnection():
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        oClient = new Client().
        oResp = oClient:Execute(RequestBuilder:Get(cBase + "/redirect/5"):Build()).
        Assert:Equals(200, oResp:StatusCode).
        Assert:Equals("hello", oResp:AsText()).
        Assert:Equals("/hello", oResp:Url:PathAndQuery).
        oClient:Close().
    end method.

    @Test.
    method public void PostRedirectedWith302BecomesGet():
        define variable oResp as Response   no-undo.
        define variable oJson as JsonObject no-undo.
        oResp = Send(RequestBuilder:Post(cBase + "/r/302?to=%2Fecho%3Fx%3D1"):Body("data", "text/plain")).
        oJson = CAST(oResp:AsJson(), JsonObject).
        Assert:Equals("GET", oJson:GetCharacter("method")).
        Assert:Equals("/echo?x=1", oJson:GetCharacter("path")).
        Assert:Equals(0, oJson:GetInteger("bodyLength")).
    end method.

    @Test.
    method public void PostRedirectedWith307KeepsMethodAndBody():
        define variable oJson as JsonObject no-undo.
        oJson = CAST(Send(RequestBuilder:Post(cBase + "/r/307?to=%2Fecho"):Body("data", "text/plain")):AsJson(), JsonObject).
        Assert:Equals("POST", oJson:GetCharacter("method")).
        Assert:Equals("data", oJson:GetCharacter("body")).
    end method.

    @Test(expected="Gallop.Http.Errors.TooManyRedirectsError").
    method public void RedirectLoopIsStopped():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:MaxRedirects = 4.
        oClient:Execute(RequestBuilder:Get(cBase + "/redirect-loop"):Build()).
    end method.

    @Test.
    method public void RedirectsCanBeDisabled():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:FollowRedirects = false.
        Assert:Equals(302, oClient:Execute(RequestBuilder:Get(cBase + "/redirect/3"):Build()):StatusCode).
        oClient:Close().
    end method.

    @Test(expected="Gallop.Http.Errors.TimeoutError").
    method public void ServerThatNeverAnswersTriggersTheReadTimeout():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:ReadTimeout = 4.
        oClient:Execute(RequestBuilder:Get(cBase + "/slow/8000"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.TimeoutError").
    method public void ServerThatStallsMidBodyTriggersTheReadTimeout():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:ReadTimeout = 4.
        oClient:Execute(RequestBuilder:Get(cBase + "/stall/8000"):Build()).
    end method.

    @Test(expected="Gallop.Http.Errors.TimeoutError").
    method public void TotalTimeoutStopsATrickleThatNeverGoesIdle():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:ReadTimeout = 30.
        oClient:TotalTimeout = 3.
        oClient:Execute(RequestBuilder:Get(cBase + "/trickle/100"):Build()).     /* 10 s of 1-byte writes */
    end method.

    @Test.
    method public void GenerousTimeoutsDoNotGetInTheWay():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:ReadTimeout = 10.
        oClient:TotalTimeout = 20.
        Assert:Equals("slow", oClient:Execute(RequestBuilder:Get(cBase + "/slow/1000"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test.
    method public void CookieSetDuringARedirectIsSentOnTheFollowUpAndLaterRequests():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:Cookies = new CookieJar().
        /* /cookie/set/... answers 302 + Set-Cookie; the redirect target echoes the Cookie header it received */
        Assert:Equals("token=s3cr3t", oClient:Execute(RequestBuilder:Get(cBase + "/cookie/set/token=s3cr3t"):Build()):AsText()).
        Assert:Equals("token=s3cr3t", oClient:Execute(RequestBuilder:Get(cBase + "/cookie/echo"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test.
    method public void WithoutAJarNoCookieComesBack():
        define variable oClient as Client no-undo.
        oClient = new Client().
        Assert:Equals("", oClient:Execute(RequestBuilder:Get(cBase + "/cookie/set/token=x"):Build()):AsText()).
        oClient:Close().
    end method.

    @Test(expected="Gallop.Http.Errors.ConnectError").
    method public void ConnectionRefusedIsAConnectError():
        /* port 1 is essentially never listening */
        Send(RequestBuilder:Get("http://127.0.0.1:1/")).
    end method.

end class.
