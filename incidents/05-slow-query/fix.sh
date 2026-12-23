#!/usr/bin/env bash
# Adds an index on the filtered column without blocking writes.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
echo "FIX started at: $(date -u +%H:%M:%S) UTC"
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -c \
  "CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_orders_item ON orders (item, created_at DESC);"
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "ANALYZE orders;"
echo "FIX finished at: $(date -u +%H:%M:%S) UTC"
