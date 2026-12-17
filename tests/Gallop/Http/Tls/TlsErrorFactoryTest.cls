/* The messages below are verbatim what OpenEdge 12.8.12 raised in the TLS fixture scenarios. */
using OpenEdge.Core.Assert.
using Gallop.Http.Errors.ExpiredCertificateError.
using Gallop.Http.Errors.HostnameMismatchError.
using Gallop.Http.Errors.TlsConfigurationError.
using Gallop.Http.Errors.TlsError.
using Gallop.Http.Errors.TlsProtocolError.
using Gallop.Http.Errors.UntrustedCertificateError.
using Gallop.Http.Tls.TlsErrorFactory.

block-level on error undo, throw.

class Gallop.Http.Tls.TlsErrorFactoryTest:

    method private character Raw(pcBody as character):
        return "Secure Socket Layer (SSL) failure. error code " + pcBody + " (9318)".
    end method.

    @Test.
    method public void UnknownIssuerIsAnUntrustedCertificateWithTheMissingFileName():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("example.com", 443,
                   Raw("-54:  unable to get local issuer certificate: for ee64a828.0 in C:\\Progress\\OpenEdge\\certs")).
        Assert:IsTrue(type-of(oErr, UntrustedCertificateError)).
        Assert:Equals("ee64a828.0", cast(oErr, UntrustedCertificateError):IssuerFile).
        Assert:Equals("C:\\Progress\\OpenEdge\\certs", cast(oErr, UntrustedCertificateError):StorePath).
        /* the message must tell the user what to do about it */
        Assert:IsTrue(index(oErr:GetMessage(1), "ee64a828.0") > 0).
        Assert:IsTrue(index(oErr:GetMessage(1), "-certstorepath") > 0).
        Assert:IsTrue(index(oErr:GetMessage(1), "example.com") > 0).
    end method.

    @Test.
    method public void SelfSignedCertificateIsUntrusted():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("localhost", 8449, Raw("-54:  self-signed certificate: for ce275665.0 in C:/store")).
        Assert:IsTrue(type-of(oErr, UntrustedCertificateError)).
        Assert:Equals("ce275665.0", cast(oErr, UntrustedCertificateError):IssuerFile).
        Assert:IsTrue(index(oErr:GetMessage(1), "self-signed") > 0).
    end method.

    @Test.
    method public void ExpiredCertificateIsDistinguishedFromUntrusted():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("localhost", 8447, Raw("-54:  certificate has expired: for eb6902af.0 in C:/store")).
        Assert:IsTrue(type-of(oErr, ExpiredCertificateError)).
        Assert:IsFalse(type-of(oErr, UntrustedCertificateError)).
        Assert:IsTrue(index(oErr:GetMessage(1), "expired") > 0).
    end method.

    @Test.
    method public void NotYetValidCertificateIsAnExpiryError():
        Assert:IsTrue(type-of(TlsErrorFactory:From("h", 1, Raw("-54:  certificate is not yet valid: for ab.0 in C:/s")),
                              ExpiredCertificateError)).
    end method.

    @Test.
    method public void HostnameMismatchCarriesBothNames():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("localhost", 8448,
                   Raw("-55:  CONNECT HostName: (localhost) does not match Certificate's CN(notlocalhost) and SAN(notlocalhost.invalid) ")).
        Assert:IsTrue(type-of(oErr, HostnameMismatchError)).
        Assert:IsTrue(index(oErr:GetMessage(1), "notlocalhost.invalid") > 0).
        Assert:IsTrue(index(oErr:GetMessage(1), "VerifyHost") > 0).     /* mentions the opt-out */
    end method.

    @Test.
    method public void BadOptionValueIsAConfigurationError():
        Assert:IsTrue(type-of(TlsErrorFactory:From("h", 1, Raw("-1:  Bad/Unsupported protocol name parameter value TLSv1.1")),
                              TlsConfigurationError)).
    end method.

    @Test.
    method public void ProtocolVersionAlertExplainsTheTls12And13Limit():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("legacy.example.com", 443, Raw("167773230:  SSL routines")).
        Assert:IsTrue(type-of(oErr, TlsProtocolError)).
        Assert:IsTrue(index(oErr:GetMessage(1), "TLS 1.2") > 0).
        Assert:IsTrue(index(oErr:GetMessage(1), "1.0") > 0).
    end method.

    @Test.
    method public void UnsupportedProtocolIsAProtocolError():
        Assert:IsTrue(type-of(TlsErrorFactory:From("h", 1, Raw("167772418:  SSL routines")), TlsProtocolError)).
    end method.

    @Test.
    method public void HandshakeFailureMentionsSniAndClientCertificates():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("h", 1, Raw("167773200:  SSL routines")).
        Assert:IsTrue(type-of(oErr, TlsProtocolError)).
        Assert:IsTrue(index(oErr:GetMessage(1), "client certificate") > 0).
    end method.

    @Test.
    method public void WrongVersionNumberMeansThePortIsNotSpeakingTls():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("h", 80, Raw("167772427:  SSL routines")).
        Assert:IsTrue(type-of(oErr, TlsProtocolError)).
        Assert:IsTrue(index(oErr:GetMessage(1), "not speaking TLS") > 0).
    end method.

    @Test.
    method public void UnrecognisedFailuresStillBecomeATlsErrorKeepingTheOriginalText():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("h", 1, "Something we have never seen (9318)").
        Assert:IsTrue(type-of(oErr, TlsError)).
        Assert:Equals("Something we have never seen (9318)", oErr:OpenEdgeMessage).
        Assert:IsTrue(index(oErr:GetMessage(1), "Something we have never seen") > 0).
    end method.

    @Test.
    method public void HostAndPortAreExposedOnTheError():
        define variable oErr as TlsError no-undo.
        oErr = TlsErrorFactory:From("api.example.com", 8443, Raw("167773200:  SSL routines")).
        Assert:Equals("api.example.com", oErr:Host).
        Assert:Equals(8443, oErr:Port).
    end method.

end class.
