#!/usr/bin/env bash
# Shared helpers for deploy.sh and rollback.sh (sourced, not executed).
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE="$DIR/state.env"
ACTIVE_CONF="$DIR/nginx/active/upstream.conf"

set -a; . "$DIR/.env"; set +a

dc() {
  docker compose --env-file "$DIR/.env" --env-file "$STATE" -f "$DIR/docker-compose.yml" "$@"
}

# write_state ACTIVE BLUE_TAG GREEN_TAG IMAGE_TAG
write_state() {
  printf 'ACTIVE=%s\nBLUE_TAG=%s\nGREEN_TAG=%s\nIMAGE_TAG=%s\n' "$1" "$2" "$3" "$4" > "$STATE.tmp"
  mv "$STATE.tmp" "$STATE"
}

load_state() {
  [ -f "$STATE" ] || write_state none none none none
  . "$STATE"
}

is_running() {
  local list
  list="$(dc ps --status running --services)"
  grep -qx "$1" <<<"$list"
}

# Point nginx at api-<colour> and reload it. Reverts the config if the test fails.
switch_to() {
  local colour="$1" prev
  mkdir -p "$(dirname "$ACTIVE_CONF")"
  prev="$(cat "$ACTIVE_CONF" 2>/dev/null || true)"
  printf 'upstream app {\n    server api-%s:8000;\n}\n' "$colour" > "$ACTIVE_CONF"
  if is_running nginx; then
    if ! dc exec -T nginx nginx -t; then
      if [ -n "$prev" ]; then printf '%s\n' "$prev" > "$ACTIVE_CONF"; fi
      echo "!! nginx config test failed, reverted"
      return 1
    fi
    dc exec -T nginx nginx -s reload
  else
    dc up -d --wait --wait-timeout 60 nginx
  fi
}
