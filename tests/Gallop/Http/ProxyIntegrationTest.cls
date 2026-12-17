/* Forward-proxy behaviour over real sockets (tests/server/proxy.py on 8888, 8889 with auth). */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.ProxyOptions.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonArray.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.ProxyIntegrationTest:

    define private variable cBase as character no-undo.

    constructor public ProxyIntegrationTest():
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
    end constructor.

    @Test.
    method public void RequestIsForwardedByTheProxyAndTheOriginSeesTheRightHost():
        define variable oClient as Client   no-undo.
        define variable oResp   as Response no-undo.
        define variable oJson   as JsonObject no-undo.
        oClient = new Client().
        oClient:Proxy = new ProxyOptions("127.0.0.1", 8888).
        oResp = oClient:Execute(RequestBuilder:Get(cBase + "/echo?via=proxy"):Header("X-Keep", "me"):Build()).
        Assert:Equals(200, oResp:StatusCode).
        oJson = cast(oResp:AsJson(), JsonObject).
        Assert:Equals("/echo?via=proxy", oJson:GetCharacter("path")).
        Assert:Equals("me", oJson:GetJsonObject("headers"):GetCharacter("X-Keep")).
        Assert:IsTrue(index(oJson:GetJsonObject("headers"):GetCharacter("Host"), "127.0.0.1:") > 0).
    end method.

    @Test.
    method public void PostBodyIsForwardedThroughTheProxy():
        define variable oClient as Client   no-undo.
        define variable oJson  as JsonObject no-undo.
        oClient = new Client().
        oClient:Proxy = new ProxyOptions("127.0.0.1", 8888).
        oJson = cast(oClient:Execute(RequestBuilder:Post(cBase + "/echo"):Body("payload", "text/plain"):Build()):AsJson(), JsonObject).
        Assert:Equals("payload", oJson:GetCharacter("body")).
    end method.

    @Test.
    method public void ProxyThatRequiresAuthAnswers407WithoutCredentials():
        define variable oClient as Client no-undo.
        oClient = new Client().
        oClient:Proxy = new ProxyOptions("127.0.0.1", 8889).
        Assert:Equals(407, oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()):StatusCode).
    end method.

    @Test.
    method public void ProxyCredentialsLetTheRequestThrough():
        define variable oClient as Client       no-undo.
        define variable oProxy  as ProxyOptions no-undo.
        oClient = new Client().
        oProxy = ProxyOptions:Parse("http://user:secret@127.0.0.1:8889").
        oClient:Proxy = oProxy.
        Assert:Equals("hello", oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()):AsText()).
    end method.

    @Test.
    method public void UnreachableProxyIsAConnectError():
        define variable oClient as Client no-undo.
        define variable lCaught as logical no-undo.
        oClient = new Client().
        oClient:ConnectTimeout = 1000.
        oClient:Proxy = new ProxyOptions("127.0.0.1", 1).
        oClient:Execute(RequestBuilder:Get(cBase + "/hello"):Build()).
        catch e as ConnectError:
            lCaught = true.
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

end class.
