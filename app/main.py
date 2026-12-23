import os
import time
import uuid
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from pydantic import BaseModel, Field

from common import QUEUE, get_pool, get_redis, init_db

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency", ["method", "path"])


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    yield


app = FastAPI(title="OrderFlow API", lifespan=lifespan)


@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        # runs for normal responses and for unhandled exceptions (which become a 500)
        route = request.scope.get("route")
        path = route.path if route else "unmatched"
        LATENCY.labels(request.method, path).observe(time.perf_counter() - start)
        REQUESTS.labels(request.method, path, status).inc()


class OrderIn(BaseModel):
    item: str = Field(min_length=1, max_length=100)
    quantity: int = Field(ge=1, le=1000)


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/ready")
def ready():
    try:
        with get_pool().connection() as conn:
            conn.execute("SELECT 1")
        get_redis().ping()
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"not ready: {exc}")
    return {"status": "ready"}


@app.post("/orders", status_code=201)
def create_order(order: OrderIn):
    order_id = str(uuid.uuid4())
    with get_pool().connection() as conn:
        conn.execute(
            "INSERT INTO orders (id, item, quantity) VALUES (%s, %s, %s)",
            (order_id, order.item, order.quantity),
        )
    get_redis().rpush(QUEUE, order_id)
    return {"id": order_id, "status": "pending"}


@app.get("/orders/{order_id}")
def get_order(order_id: uuid.UUID):
    with get_pool().connection() as conn:
        row = conn.execute(
            "SELECT id, item, quantity, status, created_at FROM orders WHERE id = %s",
            (str(order_id),),
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="order not found")
    return {"id": str(row[0]), "item": row[1], "quantity": row[2],
            "status": row[3], "created_at": row[4].isoformat()}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/version")
def version():
    return {"version": os.getenv("APP_VERSION", "unknown")}


@app.get("/orders")
def search_orders(item: str, limit: int = 10):
    limit = max(1, min(limit, 100))
    with get_pool().connection() as conn:
        rows = conn.execute(
            "SELECT id, item, quantity, status FROM orders WHERE item = %s ORDER BY created_at DESC LIMIT %s",
            (item, limit),
        ).fetchall()
    return [{"id": str(r[0]), "item": r[1], "quantity": r[2], "status": r[3]} for r in rows]
