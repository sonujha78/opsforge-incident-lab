"""Simulates a leaking batch job: opens PostgreSQL connections and never closes them."""
import os
import time

import psycopg

url = os.environ["DATABASE_URL"]
leave = int(os.environ.get("LEAVE_FREE", "3"))
refill = os.environ.get("REFILL", "0") == "1"
name = os.environ.get("HOG_NAME", "incident04-hog")

conns = []
ctl = psycopg.connect(url, application_name=name, autocommit=True)
conns.append(ctl)
max_conn = int(ctl.execute("SHOW max_connections").fetchone()[0])


def used():
    return ctl.execute(
        "SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'client backend'"
    ).fetchone()[0]


while used() < max_conn - leave:
    try:
        conns.append(psycopg.connect(url, application_name=name, autocommit=True))
    except Exception as exc:
        print("connect failed:", exc, flush=True)
        break

print(f"holding {len(conns)} connections, max_connections={max_conn}, leaving {leave} free", flush=True)

while True:
    if refill:
        # grab any slot that gets freed (for example by a restarting service)
        try:
            conns.append(psycopg.connect(url, application_name=name, autocommit=True, connect_timeout=2))
            continue
        except Exception:
            time.sleep(0.1)
    else:
        time.sleep(5)
