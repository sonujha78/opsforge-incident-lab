# Incident 05: Search query slows down because the filtered column has no index

## Summary
The new `GET /orders?item=...` endpoint filters on `item`, which had no index. As the table grew from 61 to 400,061 rows, PostgreSQL had to scan the whole table for every request. Latency went up and throughput dropped, with no errors. This was a simulated incident in my lab: I loaded 400,000 generated rows and measured with k6 (v2.4.0).

## Impact
Nothing failed (0% errors in every run), but the service got slower and could carry much less traffic:

| | Before (61 rows) | No index (400,061 rows) | With index |
|---|---|---|---|
| Query execution time | 0.101 ms | 13 to 17 ms | 0.17 ms |
| k6 average latency | 7.63 ms | about 36 ms | 8.86 ms |
| k6 p95 latency | 12.9 ms | about 52 ms | 14.9 ms |
| Throughput | 642 req/s | about 137 to 153 req/s | 555 req/s |

The query time varied between runs (16.5 ms and 13.0 ms for the same plan), so I treat these as ranges, not exact values. Load test conditions: 5 virtual users, random item values, one machine running both the load generator and the service.

## Detection
Existing alerts did not fire and, in this case, they were right not to: the `HighLatencyP95` alert needs more than 500 ms for 5 minutes, and p95 never went above about 55 ms. The service looked healthy by absolute thresholds while capacity had dropped to about a quarter.

My first attempt at a dedicated alert was wrong. I set `OrdersSearchSlow` to p95 above 100 ms, chose from my earlier measurements, but the degraded p95 was about 52 ms, so over three minutes of load (24,602 requests) it never fired. A rule that does not fire on the failure it was written for is useless. I lowered the threshold to 30 ms, which sits between the healthy p95 (about 13 to 15 ms) and the degraded p95 (about 52 ms). With the index dropped again and a clean start, the alert appeared 131 seconds after the load started (the rule waits two minutes).

## Investigation
1. Compared k6 results before and after the data growth: average latency and p95 up about 4 times, throughput down about 4 times.
2. `EXPLAIN (ANALYZE, BUFFERS)` showed a `Parallel Seq Scan on orders` with the filter `item = 'item-42'`, about 133,000 rows removed by the filter per worker, and 4,191 shared buffer hits for a query returning 10 rows.
3. The planner had chosen the sequential scan because there was no usable index on `item`.

## Root cause
The query filters on `item` and sorts by `created_at`, but the table only had a primary key. With 61 rows a full scan is as fast as anything; with 400,000 rows every request reads the whole table. Nothing warned about this when the endpoint was added, because performance only changes as data grows.

## Fix
Created a composite index on `(item, created_at DESC)` with `CREATE INDEX CONCURRENTLY`, which is designed not to block writes while it builds (I did not test writes during the build). The plan changed to `Index Scan using idx_orders_item`, execution time dropped from about 13 to 17 ms to about 0.17 ms, and k6 throughput recovered to 555 req/s. The index takes 2,896 kB next to a 32 MB table.

## Prevention
1. Added `OrdersSearchSlow` (p95 for `/orders` above 30 ms for 2 minutes) and verified it on a clean start.
2. Process: check the query plan of new queries against realistic row counts before release.
3. Trade-offs and limits I want to be upfront about: an index costs disk space and makes every insert slightly slower. The 30 ms threshold is fixed and only fits this lab's traffic; in a real system it could page for normal variation and would need tuning (or a comparison against a baseline). The test data is synthetic (5,000 distinct item values, about 80 rows each), so real data could behave differently.

## Interview answer (60 seconds)
In my lab I added a search endpoint, then loaded 400,000 rows. Nothing errored, but throughput fell from about 640 to about 150 requests per second and p95 went from 13 to 52 milliseconds. My existing alert, set at 500 milliseconds, correctly stayed quiet. `EXPLAIN ANALYZE` showed a parallel sequential scan that filtered out most of the table for each request, because the column had no index. I created the index concurrently, the plan became an index scan, and throughput recovered. I also wrote a latency alert, and my first threshold was wrong: it was above the degraded latency, so it never fired. I re-measured and moved it between healthy and degraded values, and the alert then fired during a repeat run. I would say honestly that a fixed threshold only works for this lab.
