#!/usr/bin/env bash
# Run an example against the live internet:  build/example.sh examples/01-get-json.p
# Builds a CA store once (OpenEdge's default store lacks some roots, see docs/TLS.md). Needs openssl.
set -eu
cd "$(dirname "$0")/.."
DLC="${DLC:-C:/Progress/OpenEdge}"
STORE="${GALLOP_LIVE_STORE:-$(pwd -W)/ablunit/live-store}"
mkdir -p ablunit
[ -d "$STORE" ] || bash build/make-cert-store.sh "$STORE" >/dev/null
MSYS_NO_PATHCONV=1 "$DLC/bin/_progres" -b -q -T "$(pwd -W)/ablunit" -certstorepath "$STORE" -p build/ExampleRun.p -param "$1" -cpinternal utf-8 -cpstream utf-8
