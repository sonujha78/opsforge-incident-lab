#!/usr/bin/env bash
# Switch traffic back to the previous colour/release.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_state
if [ "$ACTIVE" = "none" ]; then echo "Nothing deployed yet"; exit 1; fi

if [ "$ACTIVE" = "blue" ]; then PREV=green; PREV_TAG="$GREEN_TAG"; else PREV=blue; PREV_TAG="$BLUE_TAG"; fi
if [ "$PREV_TAG" = "none" ]; then echo "No previous release recorded"; exit 1; fi

echo ">> Rolling back from $ACTIVE to $PREV ($PREV_TAG)"
dc up -d --wait --wait-timeout 90 "api-$PREV"   # no-op if already running
switch_to "$PREV"
sleep 1

write_state "$PREV" "$BLUE_TAG" "$GREEN_TAG" "$PREV_TAG"
dc up -d --wait worker
echo ">> Live now: $(curl -fsS http://127.0.0.1:8000/version)"
