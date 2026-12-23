#!/usr/bin/env bash
# Faulty release that passes the deploy smoke test (order creation works, search is broken).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
docker build -q -f "$HERE/Dockerfile.bad2" -t ghcr.io/sonujha78/opsforge-app:bad-release2 "$HERE" >/dev/null
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
"$HOME/opsforge-deploy/scripts/deploy.sh" bad-release2
