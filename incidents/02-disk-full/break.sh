#!/usr/bin/env bash
# A service with debug logging left on appends ~8 MB per second to a file on the data disk.
set -euo pipefail
docker rm -f incident02-debug-logger >/dev/null 2>&1 || true
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
docker run -d --name incident02-debug-logger -v /mnt/opsforge-data:/data alpine sh -c '
  mkdir -p /data/app
  while true; do
    dd if=/dev/zero bs=1M count=8 >> /data/app/debug.log 2>/dev/null
    sleep 1
  done' >/dev/null
echo "debug logger started"
