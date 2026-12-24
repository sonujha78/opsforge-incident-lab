#!/usr/bin/env bash
# Restores orders from a backup without overwriting newer data.
# Steps: checksum, safety dump of the current state, restore into a scratch database,
# then copy the rows into the live database, skipping ids that already exist.
# Usage: restore.sh [backup-file]   (default: newest backup)
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BACKUP_DIR="${BACKUP_DIR:-$DIR/backups}"
FILE="${1:-$(ls -1t "$BACKUP_DIR"/orders-*.dump 2>/dev/null | head -n1 || true)}"
if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then echo "!! No backup file found"; exit 1; fi
if [ ! -f "$FILE.sha256" ]; then echo "!! No checksum file for $FILE, refusing to restore"; exit 1; fi
( cd "$(dirname "$FILE")" && sha256sum -c "$(basename "$FILE").sha256" )

pg() { dc exec -T db "$@"; }
cleanup() { pg psql -U "$POSTGRES_USER" -d postgres -c "DROP DATABASE IF EXISTS orders_restore" >/dev/null 2>&1 || true; }
trap cleanup EXIT

echo "RESTORE started at: $(date -u +%H:%M:%S) UTC"
SAFETY="$BACKUP_DIR/pre-restore-$(date -u +%Y%m%dT%H%M%SZ).dump"
echo ">> Safety dump of the current state: $SAFETY"
pg pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc < /dev/null > "$SAFETY"
chmod 600 "$SAFETY"

echo ">> Restoring $FILE into a scratch database"
pg psql -U "$POSTGRES_USER" -d postgres -c "DROP DATABASE IF EXISTS orders_restore" -c "CREATE DATABASE orders_restore"
pg pg_restore -U "$POSTGRES_USER" -d orders_restore --no-owner --no-privileges < "$FILE"

IN_BACKUP=$(pg psql -U "$POSTGRES_USER" -d orders_restore -tAc "SELECT count(*) FROM orders")
BEFORE=$(pg psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM orders")
echo ">> Rows in backup: $IN_BACKUP | rows in live database now: $BEFORE"

pg pg_dump -U "$POSTGRES_USER" -d orders_restore --data-only --table=orders --column-inserts --on-conflict-do-nothing < /dev/null \
  | pg psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -q

AFTER=$(pg psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM orders")
echo ">> Rows in live database after restore: $AFTER (added $((AFTER - BEFORE)))"
echo "RESTORE finished at: $(date -u +%H:%M:%S) UTC"
