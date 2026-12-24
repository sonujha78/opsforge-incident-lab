#!/usr/bin/env bash
# Usage: traffic.sh SECONDS. Creates about 5 orders per second, prints "epoch http_code".
END=$(( $(date +%s) + ${1:-60} ))
while [ "$(date +%s)" -lt "$END" ]; do
  code=$(curl -s -o /dev/null -w "%{http_code}" -X POST localhost:8000/orders \
    -H 'Content-Type: application/json' -d '{"item":"queue-test","quantity":1}' || echo 000)
  echo "$(date +%s) $code"
  sleep 0.2
done
