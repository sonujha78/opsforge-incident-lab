#!/usr/bin/env bash
# Removes the leaking container (the equivalent of rolling back the faulty release).
set -euo pipefail
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
docker rm -f incident03-leaky
curl -fsS http://127.0.0.1:8000/ready; echo
