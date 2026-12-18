/* Real TLS handshakes against the fixture servers started by build/test.sh (see tests/tls/gen-certs.sh).
   build/test.sh runs OpenEdge with -certstorepath pointing at the fixture CA only. */
using OpenEdge.Core.Assert.
using Gallop.Http.Client.
using Gallop.Http.Errors.ExpiredCertificateError.
using Gallop.Http.Errors.HostnameMismatchError.
using Gallop.Http.Errors.TlsError.
using Gallop.Http.Errors.TlsProtocolError.
using Gallop.Http.Errors.UntrustedCertificateError.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Tls.TlsOptions.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.Tls.TlsIntegrationTest:

    var private character cHost.

    constructor public TlsIntegrationTest():
        cHost = os-getenv("GALLOP_TLS_HOST").
        if cHost = ? or cHost = "" then cHost = "localhost".
    end constructor.

    method private JsonObject Info(piPort as integer, poClient as Client):
        var Response oResp.
        oResp = poClient:Execute(RequestBuilder:Get(substitute("https://&1:&2/tls-info", cHost, piPort)):Build()).
        Assert:Equals(200, oResp:StatusCode).
        return cast(oResp:AsJson(), JsonObject).
    end method.

    @Test.
    method public void HttpsGetWorksAndSendsSni():
        var JsonObject oJson.
        oJson = Info(8443, new Client()).
        Assert:IsTrue(oJson:GetLogical("tls")).
        Assert:Equals(cHost, oJson:GetCharacter("sni")).
    end method.

    @Test.
    method public void Tls13CanBeForced():
        var Client oClient = new Client().
        oClient:Tls:Protocols = "TLSv1.3".
        Assert:Equals("TLSv1.3", Info(8443, oClient):GetCharacter("version")).
    end method.

    @Test.
    method public void Tls12CanBeForced():
        var Client oClient = new Client().
        oClient:Tls:Protocols = "TLSv1.2".
        Assert:Equals("TLSv1.2", Info(8443, oClient):GetCharacter("version")).
    end method.

    @Test.
    method public void Tls13OnlyServerWorksWithDefaults():
        Assert:Equals("TLSv1.3", Info(8444, new Client()):GetCharacter("version")).
    end method.

    @Test.
    method public void Tls12OnlyServerWorksWithDefaults():
        Assert:Equals("TLSv1.2", Info(8445, new Client()):GetCharacter("version")).
    end method.

    @Test.
    method public void KeepAliveReusesTheTlsConnection():
        var Client oClient = new Client().
        Info(8443, oClient).
        Info(8443, oClient).
        Assert:Equals(1, oClient:Pool:IdleCount).
    end method.

    @Test.
    method public void LegacyOnlyServerGivesATypedProtocolError():
        var logical lCaught.
        var Client oClient = new Client().
        Info(8446, oClient).
        catch e as TlsProtocolError:
            lCaught = true.
            Assert:IsTrue(index(e:GetMessage(1), "TLS 1.2") > 0).
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

    @Test.
    method public void ExpiredCertificateGivesATypedError():
        var logical lCaught.
        Info(8447, new Client()).
        catch e as ExpiredCertificateError:
            lCaught = true.
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

    @Test.
    method public void WrongHostCertificateGivesATypedError():
        var logical lCaught.
        Info(8448, new Client()).
        catch e as HostnameMismatchError:
            lCaught = true.
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

    @Test.
    method public void WrongHostCanBeAcceptedByDisablingHostVerification():
        var Client oClient = new Client().
        oClient:Tls:VerifyHost = false.
        Assert:IsTrue(Info(8448, oClient):GetLogical("tls")).
    end method.

    @Test.
    method public void SelfSignedCertificateIsUntrustedAndNamesTheMissingFile():
        var logical lCaught.
        Info(8449, new Client()).
        catch e as UntrustedCertificateError:
            lCaught = true.
            Assert:IsTrue(e:IssuerFile matches "*.0").
            Assert:IsTrue(index(e:GetMessage(1), "-certstorepath") > 0).
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

    @Test.
    method public void PlainHttpPortOnHttpsGivesAProtocolError():
        var logical lCaught.
        var character cBase.
        cBase = os-getenv("GALLOP_TEST_SERVER").
        if cBase = ? or cBase = "" then cBase = "http://127.0.0.1:8765".
        new Client():Execute(RequestBuilder:Get(replace(cBase, "http://", "https://") + "/hello"):Build()).
        catch e as TlsError:
            lCaught = true.
        end catch.
        finally:
            Assert:IsTrue(lCaught).
        end finally.
    end method.

    @Test.
    method public void ClientCertificateIsPresentedToAMutualTlsServer():
        var Client oClient = new Client().
        var JsonObject oJson.
        oClient:Tls:ClientCertificate = os-getenv("GALLOP_TLS_CLIENT_PEM").
        oClient:Tls:ClientCertificatePassword = "gallop-test".
        oJson = Info(8450, oClient).
        Assert:IsFalse(oJson:IsNull("clientCert")).
    end method.

    @Test.
    method public void MutualTlsServerRejectsAClientWithoutACertificate():
        var character cMsg.
        var Client oClient = new Client().
        oClient:Tls:ReuseSession = false.
        Info(8450, oClient).
        catch e as Progress.Lang.Error:
            cMsg = e:GetClass():TypeName + ": " + e:GetMessage(1).
        end catch.
        finally:
            Assert:IsTrue(cMsg <> "").
        end finally.
    end method.

end class.
