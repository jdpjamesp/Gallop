# Gallop 0.1.1

**Use at your own risk.** Gallop is provided free, "as is", without warranty, and **with no support**: no bug-fix
commitments, security guarantees or updates. Issues and pull requests may be read, but a response is not promised.

## Fixed
- **Compiling from source failed when a database was connected.** A session with a database whose schema has a field named like a
  Gallop class (`url`, `version`, ...) gave `X is ambiguous with table1.x and table2.x (72)`, because OpenEdge resolves a bare
  `Class:Member` to a database field first. Every static call inside the library is now fully qualified, and
  `build/check-schema-clash.sh` compiles `src/` against a generated schema full of such fields so this cannot return unnoticed.
  The r-code in 0.1.0's `.pl` was never affected; only compiling from source was. Reported by a user testing against a real schema.
- Docs: the default `$DLC/certs` store misses some public roots (error 9318), with the fix.

## Install
Put `Gallop-0.1.1.pl` on the PROPATH.

**Important: the `.pl` contains r-code compiled with OpenEdge 12.8.12 and works only on that exact release.** On any other release,
including other 12.8.x updates, compile the source in `src/` yourself (every `.cls` under `src/`, with `src/` on the PROPATH). The zip
contains the source, docs and examples, and `RCODE-BUILT-WITH.txt` records the compiler release. Only OpenEdge 12.8 is tested;
Windows and Linux (12.8.12) pass the full suite.
