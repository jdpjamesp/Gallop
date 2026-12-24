# TLS with Gallop

Gallop uses OpenEdge's own client-socket TLS, so its limits apply: **TLS 1.2 and 1.3 only** (OpenEdge 12.8 rejects
TLS 1.0/1.1 outright; a server limited to those gives `TlsProtocolError`). The host name is verified unless you turn that off, and SNI is always
sent for host names (without SNI many servers fail with an opaque handshake error).

## Trusting certificates without touching `$DLC/certs`

OpenEdge trusts only what is in its certificate store (`$DLC/certs`, and that bundle is incomplete - e.g. it lacks the
issuer of example.com). You do **not** have to edit it. Build your own store and point the session at it:

    build/make-cert-store.sh C:/certs/gallop-store [--bundle ca-bundle.pem] [--no-dlc] [my-corporate-ca.pem ...]

The script needs a bash shell (Git Bash on Windows) and `openssl`.
Then start OpenEdge with `-certstorepath C:/certs/gallop-store` (command line, `.pf`, or the AppServer/PASOE
startup parameters). The store is a copy of `$DLC/certs` + a public CA bundle (the script finds the one shipped with
Git/curl/Linux, or give `--bundle`) + any extra CA/self-signed PEM files you list. Re-run it whenever you want
refreshed roots. Notes:

- `-certstorepath` is a **session startup** parameter; it cannot be passed per connection, and it *replaces* the
  default store (hence the script copies the defaults in).
- Files are named `<subject_hash>.<n>`; the script does that for you.

The default store misses some public roots, so a perfectly valid site can fail with error 9318 (for example a chain ending in
"Starfield Services Root CA - G2", hash `09789157`, was not in `$DLC/certs` in one real-world test). Building a store with a public
CA bundle, as above, fixes that.

When a certificate is not trusted, `UntrustedCertificateError` tells you exactly which file OpenEdge looked for
(`IssuerFile`), in which store (`StorePath`), and how to fix it.

## Settings (`client:Tls`, a `TlsOptions`)

| Property | Meaning |
|---|---|
| `Protocols` | `"TLSv1.2"`, `"TLSv1.3"` or both (default: both). Anything else raises `TlsConfigurationError`. |
| `Ciphers`, `SupportedGroups` | passed to OpenEdge unchanged (no spaces allowed) |
| `VerifyHost` | `false` skips the host-name check (insecure) |
| `ReuseSession` | `false` disables TLS session resumption |
| `ServerName` | SNI override (default: the URL host; never sent for IP addresses) |
| `ClientCertificate`, `ClientCertificatePassword` | mutual TLS. OpenEdge requires an **encrypted** private key (PEM with certificate + `PKCS#8` encrypted key) and the password. |

`client:ConnectTimeout` (ms, default 10000) bounds connecting including the handshake. OpenEdge reports refused,
unreachable and timed-out connects identically, so all are a `ConnectError`.

## Errors (all extend `ConnectError`)

`TlsError` (base; `Host`, `Port`, `OpenEdgeMessage` hold the raw text) -> `UntrustedCertificateError`,
`ExpiredCertificateError`, `HostnameMismatchError`, `TlsProtocolError` (no common protocol, port is not TLS, handshake
rejected, client certificate required), `TlsConfigurationError` (bad option value).

## Caveats

- TLS session resumption is process wide in OpenEdge: a connection resumed from an earlier session to the same server
  can carry that session's client certificate. Set `ReuseSession = false` on clients that must not inherit one.
- Pooled keep-alive connections are keyed by host, port and the TLS settings, so differently configured clients never
  share a connection.
