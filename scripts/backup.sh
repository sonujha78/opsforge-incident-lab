#!/usr/bin/env bash
# Logical backup of PostgreSQL. Keeps the newest KEEP archives.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BACKUP_DIR="${BACKUP_DIR:-$DIR/backups}"
KEEP="${KEEP:-7}"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="$BACKUP_DIR/orders-$STAMP.dump"
trap 'rm -f "$OUT.tmp"' EXIT

echo ">> Dumping database $POSTGRES_DB"
dc exec -T db pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$OUT.tmp"

echo ">> Verifying the archive is readable"
dc exec -T db pg_restore --list < "$OUT.tmp" > /dev/null

mv "$OUT.tmp" "$OUT"
chmod 600 "$OUT"
( cd "$BACKUP_DIR" && sha256sum "$(basename "$OUT")" > "$(basename "$OUT").sha256" )

ls -1t "$BACKUP_DIR"/orders-*.dump | tail -n +"$((KEEP + 1))" | while read -r old; do
  echo ">> Pruning $old"
  rm -f "$old" "$old.sha256"
done

echo ">> Backup complete: $OUT ($(du -h "$OUT" | cut -f1))"
