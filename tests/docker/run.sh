#!/usr/bin/env bash
# Runs the Gallop test suite on Linux in Docker.
#   OE_LINUX=/path/to/dlc  tests/docker/run.sh [PROPATH-relative test.cls ...]
# OE_LINUX is a Linux OpenEdge 12.8 install directory or Docker volume name (the one holding bin/_progres and a valid licence/progress.cfg).
# ABLUNIT_CORE_HOST=/path/to/ABLUnitCore.p: its whole folder (incl. VSCode/) is mounted, e.g. the VSCodeTestRunner folder of
# the kherring.ablunit-test-runner extension (OpenEdge itself does not ship one).
set -eu
cd "$(dirname "$0")/../.."
: "${OE_LINUX:?set OE_LINUX to a Linux OpenEdge install directory}"
# OE_LINUX is a host folder (e.g. I:\OE\dlc) or, if no such folder exists, the name of a Docker volume.
if [ -d "$OE_LINUX" ]; then
  [ -e "$OE_LINUX/bin/_progres" ] || { echo "$OE_LINUX/bin/_progres not found - is this a Linux install?"; exit 3; }
fi
docker build -q -t gallop-linux-tests tests/docker >/dev/null
extra=()
if [ -n "${ABLUNIT_CORE_HOST:-}" ]; then extra=(-v "$(dirname "$ABLUNIT_CORE_HOST"):/opt/ablunit-core:ro" -e ABLUNIT_CORE=/opt/ablunit-core/ABLUnitCore.p); fi
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W 2>/dev/null || pwd):/repo:ro" -v "$OE_LINUX:/usr/dlc:ro" "${extra[@]}" gallop-linux-tests "$@"
