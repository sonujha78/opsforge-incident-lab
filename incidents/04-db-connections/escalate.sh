#!/usr/bin/env bash
# Phase 2: the leak takes every remaining slot, then the active API restarts and cannot reconnect.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
IMAGE="ghcr.io/sonujha78/opsforge-app:sha-551b9c1"
export DATABASE_URL="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@db:5432/${POSTGRES_DB}"

load_state
echo "ESCALATE (phase 2) started at: $(date -u +%H:%M:%S) UTC (active colour: $ACTIVE)"
docker rm -f incident04-hog2 >/dev/null 2>&1 || true
docker run -d --name incident04-hog2 --network opsforge_backend \
  -v "$HERE/hog.py":/hog.py:ro \
  -e DATABASE_URL -e LEAVE_FREE=0 -e REFILL=1 -e HOG_NAME=incident04-hog2 \
  --entrypoint python "$IMAGE" /hog.py >/dev/null

for _ in $(seq 1 30); do
  docker logs incident04-hog2 2>&1 | grep -q "holding" && break
  sleep 1
done
docker logs incident04-hog2 2>&1 | tail -1
echo "restarting api-$ACTIVE (a restart or reschedule while the leak is active)"
dc restart "api-$ACTIVE"
