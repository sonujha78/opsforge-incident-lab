from fastapi.testclient import TestClient

from main import app

client = TestClient(app)  # no "with": lifespan (DB setup) is skipped in unit tests


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_metrics_exposed():
    r = client.get("/metrics")
    assert r.status_code == 200
    assert "http_requests_total" in r.text


def test_order_validation_rejects_zero_quantity():
    r = client.post("/orders", json={"item": "book", "quantity": 0})
    assert r.status_code == 422


def test_version_endpoint():
    r = client.get("/version")
    assert r.status_code == 200
    assert "version" in r.json()


def test_search_requires_item_parameter():
    r = client.get("/orders")
    assert r.status_code == 422


def test_unhandled_error_is_counted_as_500():
    from fastapi.testclient import TestClient as TC
    import main

    def boom():
        raise RuntimeError("boom")

    main.app.add_api_route("/__boom", boom)
    c = TC(main.app, raise_server_exceptions=False)
    assert c.get("/__boom").status_code == 500
    assert 'http_requests_total{method="GET",path="/__boom",status="500"} 1.0' in c.get("/metrics").text
