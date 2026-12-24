#!/usr/bin/env bash
# Simulates "DELETE FROM orders" with the WHERE clause forgotten, on the live database.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "DELETE FROM orders"
