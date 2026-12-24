/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* TLS settings for https connections; turns them into OpenEdge CONNECT options. */
using Gallop.Http.Errors.TlsConfigurationError.

block-level on error undo, throw.

class Gallop.Http.Tls.TlsOptions:

    /* SNI / name to present; blank = the host being connected to (never sent for IP addresses). */
    define public property ServerName as character no-undo initial "" get. set.
    define public property VerifyHost as logical no-undo initial true get. set.
    define public property ReuseSession as logical no-undo initial true get. set.
    /* Comma list of TLSv1.2 / TLSv1.3; blank = OpenEdge default (both). */
    define public property Protocols as character no-undo initial "" get. set.
    define public property Ciphers as character no-undo initial "" get. set.
    define public property SupportedGroups as character no-undo initial "" get. set.
    define public property ClientCertificate as character no-undo initial "" get. set.
    define public property ClientCertificatePassword as character no-undo initial "" get. set.

    method private void CheckToken(pcName as character, pcValue as character):
        define variable i as integer no-undo.
        do i = 1 to length(pcValue):
            if asc(substring(pcValue, i, 1)) <= 32 then
                undo, throw new TlsConfigurationError(
                    substitute("TLS option &1 must not contain spaces or control characters (CONNECT options are space separated).", pcName),
                    "", 0, "").
        end.
    end method.

    method private logical IsIpAddress(pcHost as character):
        define variable i as integer no-undo.
        define variable cCh as character no-undo.
        if index(pcHost, ":") > 0 then return true.
        if index(pcHost, ".") = 0 then return false.
        do i = 1 to length(pcHost):
            cCh = substring(pcHost, i, 1).
            if cCh <> "." and index("0123456789", cCh) = 0 then return false.
        end.
        return true.
    end method.

    method private character NormaliseProtocols():
        define variable i as integer no-undo.
        define variable cOne as character no-undo.
        define variable cOut as character no-undo.
        do i = 1 to num-entries(Protocols):
            cOne = trim(entry(i, Protocols)).
            case lower(cOne):
                when "tlsv1.2" then cOne = "TLSv1.2".
                when "tlsv1.3" then cOne = "TLSv1.3".
                otherwise
                    undo, throw new TlsConfigurationError(
                        substitute("Unsupported TLS protocol '&1'. OpenEdge client sockets support only TLSv1.2 and TLSv1.3 (TLS 1.0 and 1.1 are not available).", cOne),
                        "", 0, "").
            end case.
            cOut = cOut + (if cOut = "" then "" else ",") + cOne.
        end.
        return cOut.
    end method.

    /* The options to append to the host/port in a CONNECT string. */
    method public character ConnectOptions(pcHost as character):
        define variable cOut as character no-undo.
        define variable cName as character no-undo.
        define variable cProt as character no-undo.

        CheckToken("ServerName", ServerName).
        CheckToken("Ciphers", Ciphers).
        CheckToken("SupportedGroups", SupportedGroups).
        CheckToken("ClientCertificate", ClientCertificate).
        CheckToken("ClientCertificatePassword", ClientCertificatePassword).
        if ClientCertificatePassword <> "" and ClientCertificate = "" then
            undo, throw new TlsConfigurationError("ClientCertificatePassword was set without a ClientCertificate.", "", 0, "").

        cOut = "-ssl".
        cName = (if ServerName <> "" then ServerName else (if IsIpAddress(pcHost) then "" else pcHost)).
        if cName <> "" then cOut = cOut + " -servername " + cName.
        if Protocols <> "" then do:
            cProt = NormaliseProtocols().
            cOut = cOut + " -sslprotocols " + cProt.
        end.
        if Ciphers <> "" then cOut = cOut + " -sslciphers " + Ciphers.
        if SupportedGroups <> "" then cOut = cOut + " -tlssupportedgroups " + SupportedGroups.
        if not VerifyHost then cOut = cOut + " -nohostverify".
        if not ReuseSession then cOut = cOut + " -nosessionreuse".
        if ClientCertificate <> "" then do:
            cOut = cOut + " -sslAuth ssl -sslKeyFile " + ClientCertificate.
            if ClientCertificatePassword <> "" then cOut = cOut + " -sslKeyPwd " + ClientCertificatePassword.
        end.
        return cOut.
    end method.

    /* Identifies the settings, so pooled connections are never shared across different TLS setups. */
    method public character Fingerprint():
        return substitute("&1|&2|&3|&4|&5|&6|&7|&8", ServerName, VerifyHost, ReuseSession, Protocols, Ciphers,
                          SupportedGroups, ClientCertificate, ClientCertificatePassword).
    end method.

end class.
