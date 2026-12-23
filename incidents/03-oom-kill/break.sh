#!/usr/bin/env bash
# A leaking service: allocates 5 MB every 0.5 s inside a container limited to 64 MB.
set -euo pipefail
IMAGE="ghcr.io/sonujha78/opsforge-app:sha-551b9c1"
docker rm -f incident03-leaky >/dev/null 2>&1 || true
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
docker run -d --name incident03-leaky \
  --network opsforge_backend \
  --memory 64m --memory-swap 64m \
  --restart unless-stopped \
  --entrypoint python "$IMAGE" -c '
import time
data = []
while True:
    data.append(b"x" * (5 * 1024 * 1024))
    print("allocated", len(data) * 5, "MB", flush=True)
    time.sleep(0.5)
' >/dev/null
echo "leaky service started"
