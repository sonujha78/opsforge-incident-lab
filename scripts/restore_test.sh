#!/usr/bin/env bash
# Restore a backup into a throwaway PostgreSQL and compare row counts.
# Usage: restore_test.sh [backup-file]   (default: newest backup)
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BACKUP_DIR="${BACKUP_DIR:-$DIR/backups}"
FILE="${1:-$(ls -1t "$BACKUP_DIR"/orders-*.dump 2>/dev/null | head -n1 || true)}"
if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then
  echo "!! No backup file found"
  exit 1
fi

if [ -f "$FILE.sha256" ]; then
  ( cd "$(dirname "$FILE")" && sha256sum -c "$(basename "$FILE").sha256" )
else
  echo "!! Warning: no checksum file for $FILE"
fi

NAME="opsforge-restore-test"
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup

echo ">> Starting a throwaway PostgreSQL"
docker run -d --name "$NAME" -e POSTGRES_PASSWORD=restore-test postgres:17-alpine >/dev/null
for _ in $(seq 1 40); do
  # TCP check: the temporary init server only listens on the socket
  docker exec "$NAME" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1 && break
  sleep 1
done
docker exec "$NAME" pg_isready -h 127.0.0.1 -U postgres >/dev/null

START=$(date +%s)
echo ">> Restoring $FILE"
docker exec "$NAME" createdb -U postgres restore_test
docker exec -i "$NAME" pg_restore -U postgres -d restore_test --no-owner --no-privileges < "$FILE"
END=$(date +%s)

RESTORED=$(docker exec "$NAME" psql -U postgres -d restore_test -tAc "SELECT count(*) FROM orders")
LIVE=$(dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM orders" 2>/dev/null || echo "n/a")

echo ">> Restore took $((END - START))s"
echo ">> Orders in backup: $RESTORED | orders in live database: $LIVE"

if [ "$RESTORED" = "0" ] && [ "$LIVE" != "0" ] && [ "$LIVE" != "n/a" ]; then
  echo "!! Backup is empty but the live database has data"
  exit 1
fi
echo ">> Restore test PASSED"
