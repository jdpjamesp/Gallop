#!/usr/bin/env bash
# Smoke-test Gallop against real public APIs (needs internet; not part of build/test.sh).
# Builds a certificate store from a public CA bundle first (OpenEdge's default $DLC/certs lacks some roots,
# see docs/TLS.md), then runs tests/live/Live.p.
set -eu
cd "$(dirname "$0")/.."
DLC="${DLC:-C:/Progress/OpenEdge}"
STORE="${GALLOP_LIVE_STORE:-$(pwd -W)/ablunit/live-store}"
SCRATCH="$(pwd -W)/ablunit"
mkdir -p ablunit
[ -d "$STORE" ] || bash build/make-cert-store.sh "$STORE" >/dev/null
MSYS_NO_PATHCONV=1 "$DLC/bin/_progres" -b -q -T "$SCRATCH" -certstorepath "$STORE" -p tests/live/Live.p -cpinternal utf-8 -cpstream utf-8
