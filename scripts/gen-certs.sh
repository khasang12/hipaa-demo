#!/usr/bin/env bash
# Local CA + one server cert (SANs for nginx, api, db) used for every TLS hop.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p secrets && cd secrets
[ -f server.crt ] && { echo "certs exist in secrets/ (delete them to regenerate)"; exit 0; }

openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=MediConnect Demo CA" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" \
  -keyout ca.key -out ca.crt 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=localhost" -keyout server.key 2>/dev/null |
  openssl x509 -req -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -out server.crt \
    -extfile <(printf 'subjectAltName=DNS:localhost,DNS:api,DNS:db,DNS:nginx,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n') 2>/dev/null
# Containers read these as different uids (postgres copies its own 0600 copy at start).
chmod 600 ca.key
chmod 644 server.key
echo "certs written to secrets/"
