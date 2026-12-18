#!/usr/bin/env bash
# Run ABLUnit tests headless. Usage: build/test.sh <PROPATH-relative test .cls> [more...]
# With no args, runs every *Test.cls under tests/. Exits non-zero on failure.
set -u
cd "$(dirname "$0")/.."
# Windows (Git Bash) and Linux. On Linux: DLC defaults to /usr/dlc, and ABLUnitCore.p comes from $ABLUNIT_CORE or
# the kherring.ablunit-test-runner extension if present, else is searched for under $DLC.
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) WIN=1; DLC="${DLC:-C:/Progress/OpenEdge}"; SEP=";"; TMPD=ablunit; PY=python
    wpath() { pwd -W; }; NETLIB=gui ;;
  *) WIN=0; DLC="${DLC:-/usr/dlc}"; SEP=":"; TMPD=/tmp; PY="$(command -v python3 || command -v python)"
    wpath() { pwd; }; NETLIB=tty ;;
esac
CORE="${ABLUNIT_CORE:-}"
[ -f "$CORE" ] || CORE=$(ls -d "${USERPROFILE:-$HOME}"/.vscode/extensions/kherring.ablunit-test-runner-*/resources/VSCodeTestRunner/ABLUnitCore.p 2>/dev/null | sort | tail -1)
[ -f "$CORE" ] || CORE=$(find "$DLC" -name ABLUnitCore.p 2>/dev/null | head -1)
[ -f "$CORE" ] || { echo "ABLUnitCore.p not found (set ABLUNIT_CORE, or install kherring.ablunit-test-runner)"; exit 3; }
if [ $# -eq 0 ]; then
  set -- $(cd tests && find . -name '*Test.cls' | sed 's|^\./||' | sort)
fi
mkdir -p ablunit

# Local HTTP server for the integration tests (stopped on exit; only the one we started).
PORT="${GALLOP_TEST_PORT:-8765}"
$PY tests/server/server.py "$PORT" &
SERVER_PID=$!
PIDS="$SERVER_PID"

# TLS fixtures (certificates are generated on first use; needs openssl 3.4+).
[ -f tests/tls/out/server.pem ] || bash tests/tls/gen-certs.sh >/dev/null
T=tests/tls/out
tls() { $PY -W ignore tests/server/server.py "$@" & PIDS="$PIDS $!"; }
tls 8443 --tls $T/server.pem                                   # TLS 1.2 + 1.3
tls 8444 --tls $T/server.pem --min 1.3 --max 1.3               # 1.3 only
tls 8445 --tls $T/server.pem --min 1.2 --max 1.2               # 1.2 only
tls 8446 --tls $T/server.pem --min 1.0 --max 1.1               # legacy only (unsupported by OpenEdge)
tls 8447 --tls $T/expired.pem
tls 8448 --tls $T/wronghost.pem
tls 8449 --tls $T/selfsigned.pem
tls 8450 --tls $T/server.pem --client-ca $T/ca.pem             # mutual TLS
# forward proxies: open (8888) and requiring user:secret (8889)
$PY tests/server/proxy.py 8888 & PIDS="$PIDS $!"
$PY tests/server/proxy.py 8889 --auth user:secret & PIDS="$PIDS $!"
export GALLOP_TLS_HOST=localhost
export GALLOP_TLS_CLIENT_PEM="$(wpath)/tests/tls/out/client.pem"
trap 'kill $PIDS 2>/dev/null' EXIT
export GALLOP_TEST_SERVER="http://127.0.0.1:$PORT"
for _ in 1 2 3 4 5 6 7 8 9 10; do
  $PY -c "import socket,sys; socket.create_connection(('127.0.0.1',$PORT),0.5)" 2>/dev/null && break
  sleep 0.3
done
for p in 8443 8450; do
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    $PY -c "import socket; socket.create_connection(('127.0.0.1',$p),0.5)" 2>/dev/null && break
    sleep 0.3
  done
done
TESTS=""
for t in "$@"; do TESTS="$TESTS{\"test\":\"$t\"},"; done
OUT="$(wpath)/ablunit"
cat > ablunit/ablunit.json <<JSON
{"options":{"output":{"location":"$OUT","filename":"results.xml","format":"xml","writeJson":true,"updateFile":"updates.log"},
"quitOnEnd":true,"writeLog":false,"showErrorMessage":true,"throwError":true},
"tests":[${TESTS%,}]}
JSON
rm -f ablunit/results.xml
export PROPATH="$(dirname "$CORE")${SEP}src${SEP}tests${SEP}$DLC/$NETLIB/netlib/OpenEdge.Net.pl"
MSYS_NO_PATHCONV=1 "$DLC/bin/_progres" -b -q -p "$CORE" -T "$TMPD" -certstorepath "$(wpath)/tests/tls/out/trust" -cpinternal utf-8 -cpstream utf-8 -param "CFG=ablunit/ablunit.json ALIASES= ATTR_ABLUNIT_EVENT_FILE=ablunit/updates.log" | grep -v '^ABLUNIT_STATUS={"action":"\(TEST_\|COMPLETE\)'
[ -f ablunit/results.xml ] || { echo "No results.xml - see ablunit/updates.log"; exit 2; }
$PY - <<'PY'
import xml.etree.ElementTree as E
r=E.parse('ablunit/results.xml').getroot()
bad=0;n=0
for tc in r.iter('testcase'):
    n+=1
    f=tc.find('failure') if tc.find('failure') is not None else tc.find('error')
    if f is not None:
        bad+=1;print('FAIL',tc.get('classname'),tc.get('name'),'-',(f.get('message') or f.text or '')[:300])
print(f'{n-bad} passed, {bad} failed ({n} total)')
raise SystemExit(1 if bad or n==0 else 0)
PY
