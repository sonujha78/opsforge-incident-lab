#!/usr/bin/env bash
# Blue-green deploy. Usage: deploy.sh <image_tag>
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TAG="${1:?usage: deploy.sh <image_tag>}"
load_state

if [ "$IMAGE_TAG" = "$TAG" ] && [ "$ACTIVE" != "none" ]; then
  echo "Release $TAG is already live on $ACTIVE: no change"
  exit 0
fi

IMAGE="${APP_IMAGE:-opsforge-app}:$TAG"
if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  docker pull "$IMAGE" || { echo "!! Image $IMAGE not found locally or in registry"; exit 1; }
fi

if [ "$ACTIVE" = "blue" ]; then NEW=green; else NEW=blue; fi
ORIG_BLUE="$BLUE_TAG"; ORIG_GREEN="$GREEN_TAG"
if [ "$NEW" = "blue" ]; then BLUE_TAG="$TAG"; else GREEN_TAG="$TAG"; fi
write_state "$ACTIVE" "$BLUE_TAG" "$GREEN_TAG" "$IMAGE_TAG"

echo ">> Starting api-$NEW with $TAG (live traffic stays on $ACTIVE)"
if ! dc up -d --wait --wait-timeout 90 "api-$NEW"; then
  echo "!! api-$NEW did not become healthy. Traffic NOT switched."
  dc logs --tail 30 "api-$NEW" || true
  dc stop "api-$NEW" || true
  write_state "$ACTIVE" "$ORIG_BLUE" "$ORIG_GREEN" "$IMAGE_TAG"
  exit 1
fi

echo ">> Smoke test on api-$NEW before switching traffic"
SMOKE_ID="$(dc exec -T "api-$NEW" python - <<'PY'
import json, urllib.request
req = urllib.request.Request(
    "http://localhost:8000/orders",
    data=json.dumps({"item": "smoke-test", "quantity": 1}).encode(),
    headers={"Content-Type": "application/json"},
)
print(json.load(urllib.request.urlopen(req, timeout=5))["id"])
PY
)" || SMOKE_ID=""
if [ -z "$SMOKE_ID" ]; then
  echo "!! Smoke test failed: api-$NEW could not create an order. Traffic NOT switched."
  dc logs --tail 20 "api-$NEW" || true
  dc stop "api-$NEW" || true
  write_state "$ACTIVE" "$ORIG_BLUE" "$ORIG_GREEN" "$IMAGE_TAG"
  exit 1
fi
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "DELETE FROM orders WHERE id = '$SMOKE_ID'" >/dev/null
echo ">> Smoke test passed (order $SMOKE_ID created and removed)"

echo ">> Switching traffic to $NEW"
switch_to "$NEW"
sleep 1

LIVE="$(curl -fsS http://127.0.0.1:8000/version 2>/dev/null || true)"
if ! grep -q "\"$TAG\"" <<<"$LIVE"; then
  echo "!! Smoke test failed after switch (got: ${LIVE:-nothing}). Reverting."
  if [ "$ACTIVE" != "none" ]; then switch_to "$ACTIVE"; fi
  write_state "$ACTIVE" "$ORIG_BLUE" "$ORIG_GREEN" "$IMAGE_TAG"
  exit 1
fi

write_state "$NEW" "$BLUE_TAG" "$GREEN_TAG" "$TAG"
dc up -d --wait worker

echo ">> Done. Live: $LIVE (colour: $NEW)."; [ "$ACTIVE" = none ] || echo ">> api-$ACTIVE kept running for instant rollback."
