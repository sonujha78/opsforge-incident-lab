#!/usr/bin/env bash
# Installs an already-expired certificate and reloads nginx (simulates a missed renewal).
set -euo pipefail
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
"$(dirname "${BASH_SOURCE[0]}")/tls.sh" expired
