#!/usr/bin/env bash
# Shows the query plan and execution time of the search query.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c \
  "EXPLAIN (ANALYZE, BUFFERS) SELECT id, item, quantity, status FROM orders WHERE item = 'item-42' ORDER BY created_at DESC LIMIT 10;"
