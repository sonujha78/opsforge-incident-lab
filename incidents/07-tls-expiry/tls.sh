#!/usr/bin/env bash
# Local CA and certificate helper. Keys stay in ~/opsforge-deploy/tls, outside the repository.
# Usage: tls.sh init | good | soon | expired     (NO_RELOAD=1 skips the nginx reload)
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
TLS="$DEPLOY/tls"; CA="$TLS/ca"; ACTIVE="$TLS/active"

init() {
  mkdir -p "$CA/newcerts" "$ACTIVE"
  chmod 700 "$TLS" "$CA"
  cd "$CA"
  if [ -f ca.crt ]; then echo "CA already exists"; return; fi
  cat > ca.cnf << 'CNF'
[ca]
default_ca = CA_default
[CA_default]
dir = .
database = ./index.txt
new_certs_dir = ./newcerts
serial = ./serial
default_md = sha256
policy = policy_cn
unique_subject = no
[policy_cn]
commonName = supplied
[req]
distinguished_name = dn
prompt = no
[dn]
CN = OpsForge Lab CA
[v3_ca]
basicConstraints = critical,CA:TRUE
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
[v3_server]
basicConstraints = CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = DNS:nginx,DNS:localhost,IP:127.0.0.1
CNF
  : > index.txt
  echo 1000 > serial
  openssl req -x509 -new -nodes -newkey rsa:2048 -keyout ca.key -out ca.crt -days 3650 -config ca.cnf -extensions v3_ca 2>/dev/null
  chmod 600 ca.key
  echo "CA created"
}

issue() {   # issue START END (format YYYYMMDDHHMMSSZ)
  cd "$CA"
  openssl req -new -nodes -newkey rsa:2048 -keyout "$ACTIVE/server.key" -out server.csr -subj "/CN=opsforge.local" 2>/dev/null
  openssl ca -batch -config ca.cnf -cert ca.crt -keyfile ca.key -in server.csr -out "$ACTIVE/server.crt" \
    -startdate "$1" -enddate "$2" -extensions v3_server -notext 2>&1 | grep -v "^Using configuration" || true
  chmod 600 "$ACTIVE/server.key"; chmod 644 "$ACTIVE/server.crt"
}

fmt() { date -u -d "$1" +%Y%m%d%H%M%SZ; }

case "${1:-}" in
  init)    init; exit 0 ;;
  good)    issue "$(fmt '1 hour ago')"  "$(fmt '90 days')" ;;
  soon)    issue "$(fmt '1 hour ago')"  "$(fmt '3 days')" ;;
  expired) issue "$(fmt '10 days ago')" "$(fmt '1 day ago')" ;;
  *) echo "usage: tls.sh init|good|soon|expired"; exit 2 ;;
esac

openssl x509 -in "$ACTIVE/server.crt" -noout -subject -dates
if [ "${NO_RELOAD:-0}" != "1" ]; then
  . "$DEPLOY/scripts/lib.sh"
  dc exec -T nginx nginx -t
  dc exec -T nginx nginx -s reload
fi
