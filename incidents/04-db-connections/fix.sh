#!/usr/bin/env bash
# Stops the leaking job, then makes sure the API is back.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
load_state
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
docker rm -f incident04-hog incident04-hog2 >/dev/null 2>&1 || true
if ! curl -fsS http://127.0.0.1:8000/ready >/dev/null 2>&1; then
  echo "service not ready yet, restarting api-$ACTIVE"
  dc restart "api-$ACTIVE"
fi
for _ in $(seq 1 40); do
  if curl -fsS http://127.0.0.1:8000/ready 2>/dev/null; then echo; echo "READY at: $(date -u +%H:%M:%S) UTC"; exit 0; fi
  sleep 2
done
echo "!! service did not recover within 80 seconds"
exit 1
