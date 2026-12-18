# Gallop 0.1.2

**Use at your own risk.** Gallop is provided free, "as is", without warranty, and **with no support**: no bug-fix
commitments, security guarantees or updates. Issues and pull requests may be read, but a response is not promised.

## Changed
- No change in library behaviour. The source now uses `var` statements instead of `define variable`, with objects initialised in
  the declaration where ABL allows it, and unused variables are removed.
- Benchmarks are re-measured with `_progres -q` for every client, which was previously missing and understated the stock
  `OpenEdge.Net` client. Gallop is still roughly 15-40x faster than the stock client from 1 MB up, and level with or faster than
  .NET `HttpClient` on large bodies. See the README tables (Windows and Linux).

## Install
Put `Gallop-0.1.2.pl` on the PROPATH.

**Important: the `.pl` contains r-code compiled with OpenEdge 12.8.12 and works only on that exact release.** On any other release,
including other 12.8.x updates, compile the source in `src/` yourself (every `.cls` under `src/`, with `src/` on the PROPATH). The zip
contains the source, docs and examples, and `RCODE-BUILT-WITH.txt` records the compiler release. Only OpenEdge 12.8 is tested;
Windows and Linux (12.8.12) pass the full suite.
