#!/usr/bin/env bash
# Stops the writer first (deleting a file a process still holds open would not free the space), then reclaims it.
set -euo pipefail
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
docker stop incident02-debug-logger >/dev/null
docker run --rm -v /mnt/opsforge-data:/data alpine sh -c 'ls -lh /data/app; rm -f /data/app/debug.log'
docker rm incident02-debug-logger >/dev/null
df -h /mnt/opsforge-data
