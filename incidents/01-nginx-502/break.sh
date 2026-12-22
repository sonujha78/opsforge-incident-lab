#!/usr/bin/env bash
# Simulates a bad manual edit: nginx is pointed at the wrong upstream port.
set -euo pipefail
DEPLOY="${DEPLOY:-$HOME/opsforge-deploy}"
. "$DEPLOY/scripts/lib.sh"

CONF="$DEPLOY/nginx/active/upstream.conf"
echo "BREAK started at: $(date -u +%H:%M:%S) UTC"
sed -i 's/:8000;/:8080;/' "$CONF"
cat "$CONF"
dc exec -T nginx nginx -t          # passes: the syntax is fine, the port is wrong
dc exec -T nginx nginx -s reload
echo "Nginx reloaded with the wrong port."
