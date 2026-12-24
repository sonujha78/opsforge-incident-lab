#!/usr/bin/env bash
# Usage: break.sh stop|freeze
#   stop   = the worker container is stopped (the process is gone)
#   freeze = the worker process is paused with SIGSTOP (it looks alive but does no work)
set -euo pipefail
MODE="${1:?usage: break.sh stop|freeze}"
echo "BREAK ($MODE) started at: $(date -u +%H:%M:%S) UTC"
case "$MODE" in
  stop)   docker stop opsforge-worker-1 >/dev/null ;;
  freeze) docker kill --signal=SIGSTOP opsforge-worker-1 >/dev/null ;;
  *) echo "mode must be stop or freeze"; exit 2 ;;
esac
