#!/usr/bin/env bash
# Issues a fresh 90-day certificate, reloads nginx, then waits until the server actually presents it.
set -euo pipefail
HERE="$(dirname "${BASH_SOURCE[0]}")"
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
CA="$DEPLOY/tls/ca/ca.crt"
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
"$HERE/tls.sh" good

for i in $(seq 1 20); do
  if curl -sS --cacert "$CA" -o /dev/null https://localhost:8443/ready 2>/dev/null; then
    echo "FIX verified at: $(date -u +%H:%M:%S) UTC: HTTPS answers with a valid certificate"
    exit 0
  fi
  sleep 1
done
echo "!! Server still does not present a valid certificate after 20 s"
exit 1
