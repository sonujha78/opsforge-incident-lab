#!/usr/bin/env bash
# Full drill: backup, new orders, accidental DELETE, optional alert watch, restore, measurements.
# Usage: WATCH_ALERT=MassDelete ./run.sh
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"
WATCH="${WATCH_ALERT:-MassDelete}"
OUT=/tmp/inc10; rm -rf "$OUT"; mkdir -p "$OUT"

q()      { dc exec -T db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "$1"; }
code()   { curl -s -o /dev/null -w '%{http_code}' "$@" || true; }
mkorder(){ curl -s -X POST localhost:8000/orders -H 'Content-Type: application/json' -d "{\"item\":\"$1\",\"quantity\":1}" \
           | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])"; }
alerts_n(){ curl -s localhost:9093/api/v2/alerts | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))'; }
alert_on(){ curl -s localhost:9093/api/v2/alerts | python3 -c "import sys,json; n='$1'; sys.exit(0 if any(a['labels']['alertname']==n for a in json.load(sys.stdin)) else 1)"; }

until [ "$(alerts_n)" = "0" ]; do echo "$(date -u +%H:%M:%S) पुराना अलर्ट बाकी है, इंतज़ार..."; sleep 15; done
echo "clean: कोई active अलर्ट नहीं"

OLD_ID=$(q "SELECT id FROM orders ORDER BY created_at ASC LIMIT 1")
ROWS_AT_BACKUP=$(q "SELECT count(*) FROM orders")
if [ -z "$OLD_ID" ] || [ "$ROWS_AT_BACKUP" -lt 1 ]; then echo "!! no orders to protect, aborting before anything destructive"; exit 1; fi

echo "== 1. backup =="
"$DEPLOY/scripts/backup.sh"
BACKUP_FILE=$(ls -1t "$DEPLOY"/backups/orders-*.dump | head -n1)
BACKUP_TS=$(stat -c %Y "$BACKUP_FILE")
echo "rows at backup: $ROWS_AT_BACKUP"

echo "== 2. 25 orders created AFTER the backup =="
NEW_ID=""
for i in $(seq 1 25); do NEW_ID=$(mkorder after-backup); done
sleep 8
ROWS_BEFORE=$(q "SELECT count(*) FROM orders")
echo "rows now: $ROWS_BEFORE"
echo "old order: HTTP $(code localhost:8000/orders/$OLD_ID) | order created after the backup: HTTP $(code localhost:8000/orders/$NEW_ID)"

echo "== 3. the accident =="
T_DEL=$(date +%s)
BACKUP_AGE=$((T_DEL - BACKUP_TS))
"$HERE/break.sh"
AFTER_DEL=$(q "SELECT count(*) FROM orders")
DUR_ID=$(mkorder during-incident)
echo "rows after delete: $AFTER_DEL"
echo "what users see: old order HTTP $(code localhost:8000/orders/$OLD_ID) | creating a new order HTTP 201 (id $DUR_ID) | /ready: $(curl -s localhost:8000/ready)"

echo "== 4. watching for alert '$WATCH' (up to 120 s) =="
DETECT=""
for i in $(seq 1 60); do
  if alert_on "$WATCH"; then DETECT=$(( $(date +%s) - T_DEL )); break; fi
  sleep 2
done
echo "alert $WATCH appeared: ${DETECT:-NEVER} seconds after the delete"
echo "alerts active now: $(curl -s localhost:9093/api/v2/alerts | python3 -c 'import sys,json; print(sorted(a["labels"]["alertname"] for a in json.load(sys.stdin)))')"

echo "== 5. restore =="
T_R0=$(date +%s)
"$DEPLOY/scripts/restore.sh"
T_R1=$(date +%s)
RESTORE_SECONDS=$((T_R1 - T_R0))

ROWS_AFTER_RESTORE=$(q "SELECT count(*) FROM orders")
LOST=$(( ROWS_BEFORE - (ROWS_AFTER_RESTORE - 1) ))
echo "== 6. results =="
echo "old order now: HTTP $(code localhost:8000/orders/$OLD_ID) (expected 200)"
echo "order created during the incident: HTTP $(code localhost:8000/orders/$DUR_ID) (expected 200, kept)"
echo "order created after the backup: HTTP $(code localhost:8000/orders/$NEW_ID) (expected 404, lost)"
echo "SUMMARY rows: at_backup=$ROWS_AT_BACKUP before_delete=$ROWS_BEFORE after_delete=$AFTER_DEL after_restore=$ROWS_AFTER_RESTORE"
echo "SUMMARY backup_age_at_delete=${BACKUP_AGE}s restore_script=${RESTORE_SECONDS}s rows_lost=$LOST"

echo "$BACKUP_AGE" > "$OUT/backup_age"; echo "$RESTORE_SECONDS" > "$OUT/restore_seconds"; echo "$LOST" > "$OUT/lost"
echo "$ROWS_AT_BACKUP" > "$OUT/rows_at_backup"; echo "$ROWS_BEFORE" > "$OUT/rows_before"
if [ -n "$DETECT" ] && [ "$DETECT" -gt 0 ]; then echo "$DETECT" > "$OUT/detect"; fi

q "DELETE FROM orders WHERE item IN ('after-backup','during-incident')" > /dev/null
echo "final rows after test cleanup: $(q 'SELECT count(*) FROM orders') (started with $ROWS_AT_BACKUP)"
