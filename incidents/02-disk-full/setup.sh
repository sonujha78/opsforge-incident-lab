#!/usr/bin/env bash
# Creates a separate 300 MB "data disk" so the incident cannot touch the real root filesystem.
set -euo pipefail
IMG=/var/tmp/opsforge-data.img
MNT=/mnt/opsforge-data
if mountpoint -q "$MNT"; then echo "already mounted"; df -h "$MNT"; exit 0; fi
dd if=/dev/zero of="$IMG" bs=1M count=300 status=none
mkfs.ext4 -q -F "$IMG"
sudo mkdir -p "$MNT"
sudo mount -o loop "$IMG" "$MNT"
sudo chmod 777 "$MNT"
df -h "$MNT"
