#!/usr/bin/env bash
# Builds the faulty image locally and deploys it with the current deploy script.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
docker build -q -f "$HERE/Dockerfile.bad" -t ghcr.io/sonujha78/opsforge-app:bad-release "$HERE" >/dev/null
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
"$HOME/opsforge-deploy/scripts/deploy.sh" bad-release
