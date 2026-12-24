# Gallop 0.1.3

**Use at your own risk.** Gallop is provided free, "as is", without warranty, and **with no support**: no bug-fix
commitments, security guarantees or updates. Issues and pull requests may be read, but a response is not promised.

## Fixed
- With `Client:TraceBodies` on, `Execute` failed with "Invalid character data found in MEMPTR" (12012) when a text response was
  compressed, was not UTF-8, or was cut by `TraceBodyLimit` inside a multibyte character. Response bodies are now traced after
  decompression, and a body that cannot be shown is noted in the trace instead of failing the request. At most 30000 bytes of a
  body are traced.

## Added
- [Getting started](https://github.com/jdpjamesp/Gallop/blob/v0.1.3/docs/GETTING-STARTED.md): installation and copy-and-paste
  examples for the common jobs, with a full
  [API reference](https://github.com/jdpjamesp/Gallop/blob/v0.1.3/docs/API-REFERENCE.md).
- The zip now includes `build/make-cert-store.sh`, which builds a certificate store for sites OpenEdge does not trust by default.

## Changed
- Corrections to the topic docs where they had drifted from the code.

## Install
Put `Gallop-0.1.3.pl` on the PROPATH.

**Important: the `.pl` contains r-code compiled with OpenEdge 12.8.12 and works only on that exact release.** On any other release,
including other 12.8.x updates, compile the source in `src/` yourself (every `.cls` under `src/`, with `src/` on the PROPATH). The zip
contains the source, docs and examples, and `RCODE-BUILT-WITH.txt` records the compiler release. Only OpenEdge 12.8 is tested;
Windows and Linux (12.8.12) pass the full suite.
