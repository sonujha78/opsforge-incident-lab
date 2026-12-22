#!/usr/bin/env bash
# Restores nginx to the active colour recorded in state.env.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"

load_state
echo "FIX started at: $(date -u +%H:%M:%S) UTC (active colour: $ACTIVE)"
switch_to "$ACTIVE"
sleep 1
curl -fsS http://127.0.0.1:8000/ready; echo
