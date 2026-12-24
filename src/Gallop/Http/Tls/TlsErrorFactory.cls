/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Turns the text OpenEdge raises for a failed TLS connect into a typed, actionable error. */
using Gallop.Http.Errors.ExpiredCertificateError.
using Gallop.Http.Errors.HostnameMismatchError.
using Gallop.Http.Errors.TlsConfigurationError.
using Gallop.Http.Errors.TlsError.
using Gallop.Http.Errors.TlsProtocolError.
using Gallop.Http.Errors.UntrustedCertificateError.

block-level on error undo, throw.

class Gallop.Http.Tls.TlsErrorFactory:

    /* Text after "for " up to " in ": the issuer file; remainder (minus trailing "(nnnn)"): the store. */
    method private static void ParseIssuer(pcText as character, output pcFile as character, output pcStore as character):
        define variable iFor as integer no-undo.
        define variable iIn as integer no-undo.
        define variable iEnd as integer no-undo.
        pcFile = "".
        pcStore = "".
        iFor = index(pcText, ": for ").
        if iFor = 0 then return.
        iIn = index(pcText, " in ", iFor).
        if iIn = 0 then return.
        pcFile = trim(substring(pcText, iFor + 6, iIn - iFor - 6)).
        pcStore = trim(substring(pcText, iIn + 4)).
        iEnd = r-index(pcStore, " (").
        if iEnd > 0 and substring(pcStore, length(pcStore)) = ")" then pcStore = trim(substring(pcStore, 1, iEnd - 1)).
    end method.

    method public static TlsError From(pcHost as character, piPort as integer, pcOeMessage as character):
        define variable cLow as character no-undo.
        define variable cTarget as character no-undo.
        define variable cFile as character no-undo.
        define variable cStore as character no-undo.
        define variable iPos as integer no-undo.

        cLow = lower(pcOeMessage).
        cTarget = substitute("&1:&2", pcHost, piPort).

        if index(cLow, "does not match certificate") > 0 then do:
            iPos = index(pcOeMessage, "Certificate's").
            return new HostnameMismatchError(
                substitute("The certificate presented by &1 is not valid for host '&2' (&3). Fix the URL, or set TlsOptions:VerifyHost = false to skip this check (insecure).",
                           cTarget, pcHost, trim(if iPos > 0 then substring(pcOeMessage, iPos) else pcOeMessage)),
                pcHost, piPort, pcOeMessage).
        end.
        if index(cLow, "certificate has expired") > 0 or index(cLow, "not yet valid") > 0 then
            return new ExpiredCertificateError(
                substitute("The certificate presented by &1 has expired or is not yet valid (&2).", cTarget, trim(pcOeMessage)),
                pcHost, piPort, pcOeMessage).
        if index(cLow, "unable to get local issuer") > 0 or index(cLow, "self-signed") > 0
           or index(cLow, "self signed") > 0 or index(cLow, "unable to verify") > 0 then do:
            ParseIssuer(pcOeMessage, output cFile, output cStore).
            return new UntrustedCertificateError(
                substitute("The certificate presented by &1 is not trusted (&2). OpenEdge looked for the issuer certificate file '&3' in '&4'. Add the issuing CA there, or start the session with -certstorepath <dir> pointing at a store built by build/make-cert-store.sh (see docs/TLS.md).",
                           cTarget, (if index(cLow, "self-signed") > 0 or index(cLow, "self signed") > 0 then "self-signed certificate" else "unknown issuer"),
                           cFile, cStore),
                pcHost, piPort, pcOeMessage, cFile, cStore).
        end.
        if index(cLow, "bad/unsupported") > 0 then
            return new TlsConfigurationError(
                substitute("OpenEdge rejected a TLS option for &1: &2", cTarget, trim(pcOeMessage)), pcHost, piPort, pcOeMessage).
        if index(pcOeMessage, "167772427") > 0 then
            return new TlsProtocolError(
                substitute("&1 is not speaking TLS (wrong version number). Is it a plain http port?", cTarget), pcHost, piPort, pcOeMessage).
        if index(pcOeMessage, "167773230") > 0 or index(pcOeMessage, "167772418") > 0 then
            return new TlsProtocolError(
                substitute("&1 does not offer a TLS version this client supports. OpenEdge client sockets speak TLS 1.2 and 1.3 only; servers limited to TLS 1.0/1.1 cannot be reached.", cTarget),
                pcHost, piPort, pcOeMessage).
        if index(pcOeMessage, "167773200") > 0 then
            return new TlsProtocolError(
                substitute("TLS handshake with &1 failed. Common causes: the server requires a client certificate (set TlsOptions:ClientCertificate), no common cipher or protocol, or it needs SNI for a different server name (TlsOptions:ServerName).", cTarget),
                pcHost, piPort, pcOeMessage).
        return new TlsError(
            substitute("TLS connection to &1 failed: &2", cTarget, trim(pcOeMessage)), pcHost, piPort, pcOeMessage).
    end method.

end class.
