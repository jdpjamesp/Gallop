#!/usr/bin/env bash
# Build a certificate store for OpenEdge TLS clients, so you never have to touch $DLC/certs.
#
#   build/make-cert-store.sh <output-dir> [--bundle <ca-bundle.pem>] [--no-dlc] [extra-ca.pem ...]
#
# The store contains (later sources never overwrite earlier ones):
#   1. extra CA files you list (a private/corporate CA, a self-signed server cert you trust)
#   2. a public CA bundle (--bundle; default: the first of the usual locations that exists, e.g. curl's/Git's)
#   3. everything in $DLC/certs (skip with --no-dlc)
# Then start your OpenEdge session with   -certstorepath <output-dir>
# (put it in your .pf or the agent's/PASOE's startup parameters). -certstorepath REPLACES the
# default $DLC/certs store, which is why the public CAs are copied in as well.
set -eu
export MSYS_NO_PATHCONV=1
OUT=""; BUNDLE=""; USE_DLC=1; EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --bundle) BUNDLE="$2"; shift 2;;
    --no-dlc) USE_DLC=0; shift;;
    -h|--help) sed -n 2,14p "$0"; exit 0;;
    *) if [ -z "$OUT" ]; then OUT="$1"; else EXTRA+=("$1"); fi; shift;;
  esac
done
[ -n "$OUT" ] || { echo "usage: $0 <output-dir> [--bundle file] [--no-dlc] [extra-ca.pem ...]"; exit 1; }
command -v openssl >/dev/null || { echo "openssl not found"; exit 1; }
DLC="${DLC:-C:/Progress/OpenEdge}"
if [ -z "$BUNDLE" ]; then
  for c in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt \
           "/c/Program Files/Git/mingw64/etc/ssl/certs/ca-bundle.crt" /mingw64/etc/ssl/certs/ca-bundle.crt; do
    [ -f "$c" ] && { BUNDLE="$c"; break; }
  done
fi
mkdir -p "$OUT"
added=0
# store_cert <file with one certificate>: name it <subject_hash>.<n> unless an identical cert is already there
store_cert() {
  local f=$1 h n=0 fp
  h=$(openssl x509 -in "$f" -noout -subject_hash 2>/dev/null) || return 0
  fp=$(openssl x509 -in "$f" -noout -fingerprint -sha256)
  while [ -e "$OUT/$h.$n" ]; do
    [ "$(openssl x509 -in "$OUT/$h.$n" -noout -fingerprint -sha256)" = "$fp" ] && return 0
    n=$((n+1))
  done
  openssl x509 -in "$f" -outform PEM -out "$OUT/$h.$n"
  added=$((added+1))
}
# split a PEM bundle into single certificates
split_bundle() {
  local tmp="$OUT/.split.$$"; mkdir -p "$tmp"
  awk -v d="$tmp" '/BEGIN CERTIFICATE/{n++} n{print > (d "/c" n ".pem")}' "$1"
  for c in "$tmp"/c*.pem; do [ -f "$c" ] && store_cert "$c"; done
  rm -rf "$tmp"
}
for f in "${EXTRA[@]+"${EXTRA[@]}"}"; do split_bundle "$f"; done
[ -n "$BUNDLE" ] && split_bundle "$BUNDLE" || echo "note: no public CA bundle found (use --bundle)"
if [ "$USE_DLC" = 1 ] && [ -d "$DLC/certs" ]; then
  for f in "$DLC"/certs/*; do [ -f "$f" ] && split_bundle "$f"; done
fi
echo "certificate store ready: $OUT  ($(ls "$OUT" | wc -l) certificates, $added added)"
echo "start OpenEdge with:  -certstorepath $OUT"
