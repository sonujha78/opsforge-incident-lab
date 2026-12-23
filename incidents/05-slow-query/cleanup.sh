#!/usr/bin/env bash
# Removes the generated test rows so later incidents and backups stay small. Keeps the real orders.
# VACUUM cannot run inside a multi-command string, so each statement is its own psql call.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
psql_run() { dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"; }
psql_run -c "DELETE FROM orders WHERE item LIKE 'item-%'"
psql_run -c "VACUUM FULL orders"
psql_run -c "ANALYZE orders"
echo "orders left: $(psql_run -tAc 'SELECT count(*) FROM orders')"
