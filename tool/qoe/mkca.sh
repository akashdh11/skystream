#!/bin/bash
# mkca.sh OUT_DIR [vm]: the QoE suite's test CA and the leaf for server.py's TLS 1.3-only port (P2 Part 1, tls13-only).
#   ca.pem / ca.key       P-256, CA:TRUE pathlen:0, name-constrained to the suite's addresses (127.0.0.1, the
#                         emulators' 10.0.2.2, the VMs' 10.211.55.2) and qoe.test: a leaked key signs for nothing else.
#                         With `vm` to qoe.test alone: Dart's own TLS knows no constraint on addresses and refuses a
#                         CA that has one ("unsupported name constraint type", Ubuntu, 2026-12-23). A key leaked from
#                         there could sign for an address too, but for no real site, and the guests forget their CA
#                         at a round's end. So do Android's emulators, whose proxy in the app is Dart's as well.
#                         Nowhere else: the simulator keeps its CAs
#   leaf.pem / leaf.key   the server's certificate for those addresses, valid 7 days
# Made fresh for each run (run.sh), into a folder only the owner can read. SHA-256 and the key identifiers are
# asked for by name: macOS's own openssl (LibreSSL) signs a request with SHA-1 and leaves them out by default, and
# Python's TLS refuses both.
set -euo pipefail
OUT=$1
umask 077
permitted='permitted;IP:127.0.0.1/255.255.255.255,permitted;IP:10.0.2.2/255.255.255.255,permitted;IP:10.211.55.2/255.255.255.255,permitted;DNS:qoe.test'
[ "${2:-}" = vm ] && permitted='permitted;DNS:qoe.test'
mkdir -p "$OUT"
cd "$OUT"
openssl ecparam -name prime256v1 -genkey -noout -out ca.key
openssl req -x509 -new -sha256 -key ca.key -days 7 -subj '/CN=SkyStream QoE test CA' -out ca.pem \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' -addext 'subjectKeyIdentifier=hash' \
  -addext "nameConstraints=critical,$permitted"
openssl ecparam -name prime256v1 -genkey -noout -out leaf.key
openssl req -new -key leaf.key -subj '/CN=qoe.test' -out leaf.csr
printf '%s\n' 'subjectAltName=IP:127.0.0.1,IP:10.0.2.2,IP:10.211.55.2,DNS:qoe.test' 'extendedKeyUsage=serverAuth' \
  'keyUsage=critical,digitalSignature' 'basicConstraints=critical,CA:FALSE' 'subjectKeyIdentifier=hash' \
  'authorityKeyIdentifier=keyid' > leaf.ext
openssl x509 -req -sha256 -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 7 -extfile leaf.ext -out leaf.pem 2> /dev/null
rm -f leaf.csr leaf.ext ca.srl
