#!/usr/bin/env bash
# Rolls back to the previous release, then stops the faulty colour so it cannot come back by accident.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
"$DEPLOY/scripts/rollback.sh"
. "$DEPLOY/scripts/lib.sh"
load_state
if [ "$ACTIVE" = "green" ]; then OTHER=blue; else OTHER=green; fi
dc stop "api-$OTHER" >/dev/null
if [ "$OTHER" = "blue" ]; then write_state "$ACTIVE" none "$GREEN_TAG" "$IMAGE_TAG"; else write_state "$ACTIVE" "$BLUE_TAG" none "$IMAGE_TAG"; fi
echo "FIX finished at: $(date -u +%H:%M:%S) UTC (live colour: $ACTIVE)"
