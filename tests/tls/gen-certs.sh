#!/usr/bin/env bash
# Generates throw-away TLS fixtures for the Gallop TLS tests into tests/tls/out (git-ignored).
# Usage: tests/tls/gen-certs.sh [outdir]      Needs openssl 3.4+ (for -not_before/-not_after).
set -euo pipefail
OUT="${1:-$(dirname "$0")/out}"
mkdir -p "$OUT"; cd "$OUT"
[ -f ca.pem ] && [ -f server.pem ] && [ -f client.pem ] && { echo "certs already in $OUT"; exit 0; }
export MSYS_NO_PATHCONV=1

# --- a private CA the tests trust ---
openssl genrsa -out ca.key 2048 2>/dev/null
openssl req -x509 -new -key ca.key -sha256 -days 3650 -subj "/CN=Gallop Test CA" -out ca.pem

# issue <name> <CN> <SAN> [extra openssl x509 args]
issue() {
  local name=$1 cn=$2 san=$3; shift 3
  openssl genrsa -out "$name.key" 2048 2>/dev/null
  openssl req -new -key "$name.key" -subj "/CN=$cn" -out "$name.csr"
  printf "subjectAltName=%s\nbasicConstraints=CA:FALSE\nextendedKeyUsage=serverAuth,clientAuth\n" "$san" > "$name.ext"
  openssl x509 -req -in "$name.csr" -CA ca.pem -CAkey ca.key -CAcreateserial -sha256 -extfile "$name.ext" "$@" -out "$name.crt" 2>/dev/null
  cat "$name.crt" "$name.key" > "$name.pem"
}

issue server   localhost            "DNS:localhost,IP:127.0.0.1" -days 825
issue wronghost notlocalhost        "DNS:notlocalhost.invalid"   -days 825
issue expired  localhost            "DNS:localhost,IP:127.0.0.1" -days 825 -not_before 20200101000000Z -not_after 20200102000000Z
issue client   "Gallop Test Client" "DNS:client.invalid"         -days 825
# OpenEdge only accepts an ENCRYPTED private key for -sslKeyFile (password: gallop-test)
openssl pkcs8 -topk8 -in client.key -out client-enc.key -passout pass:gallop-test
cat client.crt client-enc.key > client.pem

# --- a self-signed server nobody trusts ---
openssl req -x509 -newkey rsa:2048 -nodes -keyout selfsigned.key -out selfsigned.crt -sha256 -days 825 \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" 2>/dev/null
cat selfsigned.crt selfsigned.key > selfsigned.pem

# --- OpenEdge looks up trusted CAs by subject-hash file name ---
mkdir -p trust
cp ca.pem "trust/$(openssl x509 -in ca.pem -noout -subject_hash).0"
echo "generated certs in $OUT"
