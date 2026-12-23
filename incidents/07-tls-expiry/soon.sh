#!/usr/bin/env bash
# Installs a certificate that expires in 3 days (valid today, but should trigger a renewal warning).
set -euo pipefail
echo "SOON started at: $(date -u +%H:%M:%S) UTC"
"$(dirname "${BASH_SOURCE[0]}")/tls.sh" soon
