#!/usr/bin/env bash
# Removes the temporary data disk. Run only after the postmortem is written.
docker rm -f incident02-debug-logger >/dev/null 2>&1 || true
sudo umount /mnt/opsforge-data 2>/dev/null || true
sudo rmdir /mnt/opsforge-data 2>/dev/null || true
rm -f /var/tmp/opsforge-data.img
echo "data disk removed"
