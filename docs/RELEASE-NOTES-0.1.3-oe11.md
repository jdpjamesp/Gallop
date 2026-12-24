# Gallop 0.1.3 for OpenEdge 11.6/11.7

**Use at your own risk.** Gallop is provided free, "as is", without warranty, and **with no support**: no bug-fix
commitments, security guarantees or updates. Issues and pull requests may be read, but a response is not promised.

A separate backport of Gallop 0.1.3. On OpenEdge 12.8 or later, use the
[main release](https://github.com/jdpjamesp/Gallop/releases/tag/v0.1.3) instead.

## Credit
Thanks to Sil from Discord, whose 11.6/11.7 backport this follows.

## What differs from 0.1.3
The library's behaviour is intended to be the same. The source avoids language features 11.x lacks (`var`, generic
collections) and keeps byte copies within the 32K `RAW` limit.

## Testing
**The author has not tested this on OpenEdge 11.x.** The conversion follows one used to run Gallop on 11.6/11.7, and the
converted source passes the full test suite on OpenEdge 12.8 (Windows and Linux). That does not prove 11.x behaviour, TLS
in particular. The documentation was written for 12.8.

## Install
Source only. Compile every `.cls` under `src/` with `src/` on the PROPATH.

Later fixes to the main version will not necessarily be backported.
