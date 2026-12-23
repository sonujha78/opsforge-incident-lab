#!/usr/bin/env bash
# Loads 400,000 rows. The search column (item) has no index, so every search scans the whole table.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 <<'SQL'
DROP INDEX IF EXISTS idx_orders_item;
INSERT INTO orders (id, item, quantity, status)
SELECT gen_random_uuid(), 'item-' || (g % 5000), 1 + (g % 5), 'completed'
FROM generate_series(1, 400000) AS g;
ANALYZE orders;
SELECT count(*) AS total_orders FROM orders;
SQL
