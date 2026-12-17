using OpenEdge.Core.Assert.
using Gallop.Http.Tls.TlsOptions.

block-level on error undo, throw.

class Gallop.Http.Tls.TlsOptionsTest:

    define private variable oTls as TlsOptions no-undo.

    @Setup.
    method public void Setup():
        oTls = new TlsOptions().
    end method.

    method private logical Has(pcText as character, pcPart as character):
        return index(" " + pcText + " ", " " + pcPart + " ") > 0.
    end method.

    @Test.
    method public void DefaultsAskForTlsWithSniAndVerification():
        define variable cOpts as character no-undo.
        cOpts = oTls:ConnectOptions("api.example.com").
        Assert:IsTrue(Has(cOpts, "-ssl")).
        Assert:IsTrue(Has(cOpts, "-servername api.example.com")).
        Assert:IsFalse(Has(cOpts, "-nohostverify")).
        Assert:IsFalse(Has(cOpts, "-nosessionreuse")).
        Assert:IsFalse(index(cOpts, "-sslprotocols") > 0).      /* OpenEdge default: TLS 1.2 and 1.3 */
    end method.

    @Test.
    method public void SniIsNotSentForIpAddresses():
        Assert:IsFalse(index(oTls:ConnectOptions("127.0.0.1"), "-servername") > 0).
        Assert:IsFalse(index(oTls:ConnectOptions("::1"), "-servername") > 0).
        Assert:IsFalse(index(oTls:ConnectOptions("10.20.30.40"), "-servername") > 0).
        Assert:IsTrue(index(oTls:ConnectOptions("localhost"), "-servername localhost") > 0).
    end method.

    @Test.
    method public void ServerNameCanBeOverridden():
        oTls:ServerName = "virtual.example.org".
        Assert:IsTrue(Has(oTls:ConnectOptions("10.0.0.5"), "-servername virtual.example.org")).
    end method.

    @Test.
    method public void VerifyHostAndSessionReuseCanBeSwitchedOff():
        define variable cOpts as character no-undo.
        oTls:VerifyHost = false.
        oTls:ReuseSession = false.
        cOpts = oTls:ConnectOptions("h").
        Assert:IsTrue(Has(cOpts, "-nohostverify")).
        Assert:IsTrue(Has(cOpts, "-nosessionreuse")).
    end method.

    @Test.
    method public void ProtocolsCiphersAndGroupsAreForwarded():
        define variable cOpts as character no-undo.
        oTls:Protocols = "tlsv1.3, TLSv1.2".
        oTls:Ciphers = "ECDHE-RSA-AES128-GCM-SHA256,ECDHE-RSA-AES256-GCM-SHA384".
        oTls:SupportedGroups = "P-256:P-384".
        cOpts = oTls:ConnectOptions("h").
        Assert:IsTrue(Has(cOpts, "-sslprotocols TLSv1.3,TLSv1.2")).         /* normalised */
        Assert:IsTrue(Has(cOpts, "-sslciphers ECDHE-RSA-AES128-GCM-SHA256,ECDHE-RSA-AES256-GCM-SHA384")).
        Assert:IsTrue(Has(cOpts, "-tlssupportedgroups P-256:P-384")).
    end method.

    @Test.
    method public void ClientCertificateOptionsAreForwarded():
        define variable cOpts as character no-undo.
        oTls:ClientCertificate = "C:/certs/client.pem".
        oTls:ClientCertificatePassword = "s3cret".
        cOpts = oTls:ConnectOptions("h").
        Assert:IsTrue(Has(cOpts, "-sslAuth ssl")).
        Assert:IsTrue(Has(cOpts, "-sslKeyFile C:/certs/client.pem")).
        Assert:IsTrue(Has(cOpts, "-sslKeyPwd s3cret")).
    end method.

    @Test.
    method public void FingerprintDiffersWhenSettingsDiffer():
        define variable oOther as TlsOptions no-undo.
        oOther = new TlsOptions().
        Assert:Equals(oTls:Fingerprint(), oOther:Fingerprint()).
        oOther:VerifyHost = false.
        Assert:IsTrue(oTls:Fingerprint() <> oOther:Fingerprint()).
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void TlsOneZeroIsRejectedWithAnExplanation():
        oTls:Protocols = "TLSv1.0".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void TlsOneOneIsRejected():
        oTls:Protocols = "TLSv1.1,TLSv1.2".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void UnknownProtocolNameIsRejected():
        oTls:Protocols = "SSLv3".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void WhitespaceInAValueCannotSmuggleInExtraConnectOptions():
        oTls:Ciphers = "AES128-SHA -nohostverify".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void ControlCharactersInAPasswordAreRejected():
        oTls:ClientCertificate = "client.pem".
        oTls:ClientCertificatePassword = "pw" + chr(10) + "-nohostverify".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void CertificateFileWithSpacesIsRejectedBecauseConnectOptionsAreSpaceSeparated():
        oTls:ClientCertificate = "C:/my certs/client.pem".
        oTls:ConnectOptions("h").
    end method.

    @Test(expected="Gallop.Http.Errors.TlsConfigurationError").
    method public void ClientCertificatePasswordWithoutACertificateIsAMistake():
        oTls:ClientCertificatePassword = "x".
        oTls:ConnectOptions("h").
    end method.

end class.
