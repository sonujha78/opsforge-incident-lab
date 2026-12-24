#!/usr/bin/env bash
# Restores the worker (start it, or resume it) and waits until the queue drains.
set -euo pipefail
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
docker start opsforge-worker-1 >/dev/null 2>&1 || true
docker kill --signal=SIGCONT opsforge-worker-1 >/dev/null 2>&1 || true
for i in $(seq 1 300); do
  depth=$(docker exec opsforge-redis-1 redis-cli LLEN orders:queue)
  if [ "$depth" = "0" ]; then echo "QUEUE DRAINED at: $(date -u +%H:%M:%S) UTC"; exit 0; fi
  sleep 2
done
echo "!! queue did not drain within 600 s (depth: $depth)"
exit 1
