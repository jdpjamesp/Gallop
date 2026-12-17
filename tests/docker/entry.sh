#!/usr/bin/env bash
# Container entry point: run the tests from a writable copy of the read-only repo mount.
set -eu
rm -rf /work/* /work/.[!.]* 2>/dev/null || true
tar -C /repo --exclude=.git --exclude=.builder --exclude=ablunit --exclude=.mcp.json --exclude=.vscode --exclude=dist --exclude=tests/tls/out -cf - . | tar -C /work -xf -
cd /work
exec build/test.sh "$@"
