import logging
import time

from prometheus_client import Counter, Gauge, start_http_server

from common import QUEUE, get_pool, get_redis

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("worker")

PROCESSED = Counter("worker_orders_processed_total", "Orders processed", ["result"])
QUEUE_DEPTH = Gauge("worker_queue_depth", "Pending orders in queue")


def process(order_id: str):
    time.sleep(0.2)  # simulate work
    with get_pool().connection() as conn:
        conn.execute("UPDATE orders SET status = 'completed' WHERE id = %s", (order_id,))


def main():
    start_http_server(9100)
    r = get_redis()
    log.info("worker started")
    while True:
        try:
            QUEUE_DEPTH.set(r.llen(QUEUE))
            item = r.blpop(QUEUE, timeout=5)
            if item is None:
                continue
            order_id = item[1]
            process(order_id)
            PROCESSED.labels("ok").inc()
            log.info("processed order %s", order_id)
        except Exception:
            PROCESSED.labels("error").inc()
            log.exception("processing failed")
            time.sleep(2)


if __name__ == "__main__":
    main()
