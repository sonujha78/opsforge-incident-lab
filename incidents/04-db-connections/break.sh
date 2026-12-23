#!/usr/bin/env bash
# Phase 1: a leaking batch job takes almost all connection slots, leaving only 3 free.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
IMAGE="ghcr.io/sonujha78/opsforge-app:sha-551b9c1"
export DATABASE_URL="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@db:5432/${POSTGRES_DB}"

docker rm -f incident04-hog incident04-hog2 >/dev/null 2>&1 || true
echo "BREAK (phase 1) started at: $(date -u +%H:%M:%S) UTC"
docker run -d --name incident04-hog --network opsforge_backend \
  -v "$HERE/hog.py":/hog.py:ro \
  -e DATABASE_URL -e LEAVE_FREE=3 -e REFILL=0 -e HOG_NAME=incident04-hog \
  --entrypoint python "$IMAGE" /hog.py >/dev/null

for _ in $(seq 1 30); do
  docker logs incident04-hog 2>&1 | grep -q "holding" && break
  sleep 1
done
docker logs incident04-hog 2>&1 | tail -2
