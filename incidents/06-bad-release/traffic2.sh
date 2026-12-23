#!/usr/bin/env bash
# Usage: traffic2.sh SECONDS. Searches orders about 4 times per second, prints "epoch http_code".
END=$(( $(date +%s) + ${1:-60} ))
while [ "$(date +%s)" -lt "$END" ]; do
  code=$(curl -s -o /dev/null -w "%{http_code}" "localhost:8000/orders?item=laptop&limit=1" || echo 000)
  echo "$(date +%s) $code"
  sleep 0.2
done
