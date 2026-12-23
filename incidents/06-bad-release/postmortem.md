# Incident 06: A bad release passes health checks and breaks real requests

## Summary
A release with a schema bug (the order INSERT used a column that does not exist) was deployed with blue-green. It passed every health check and the old deploy smoke test, which only called `/version`, so it went live and every order creation returned HTTP 500. The investigation then showed a second problem: my API metrics did not count unhandled exceptions as 500 responses, so the error-rate alert could not see this kind of failure at all. I fixed both and re-tested. This was a simulated incident in my lab: the faulty images were built by patching one line of the application.

## Impact
First run, release `bad-release` (06:20:47 UTC): live for about 5 minutes. During that time users received 500 on 1,189 order requests (1,189 of 1,189 sent, about 4 requests per second), against 82 successful requests of the same kind in the baseline. Rollback took 21 seconds (06:26:00 to 06:26:21 UTC) and the next 50 requests were all successful.

## Detection
1. Deploy smoke test (old version): it passed the faulty release, because `/version` does not touch the database.
2. Alerts: nothing fired in the first run. The API's metrics showed `NO 5xx SERIES`, because an unhandled exception skipped the code that counts a response, so `HighErrorRate` never saw the 1,189 failures. My reading of the cause is that the middleware only counted after `call_next` returned a response. I confirmed the fix with a unit test and with the later run, but I did not isolate the framework behaviour any further.
3. After the fix to the middleware, a second faulty release (a broken search query that the smoke test does not cover) was detected by `HighErrorRate` 139 seconds after it went live. The rule requires a 5% error rate for 2 minutes, so most of that delay is deliberate. The API metrics then showed about 624 5xx responses in the window, against 580 seen by my client, which is consistent given the different counting windows.

## Investigation
1. Health looked fine: `/health`, `/ready` and `/version` all answered normally, so the checks that started the release were green.
2. Client-side status codes showed only 500 for order creation.
3. The API container log showed `psycopg.errors.UndefinedColumn: column "qty" of relation "orders" does not exist` with the failing line in `create_order`.
4. Server-side metrics showed no 5xx at all, which exposed the metrics gap.

## Root cause
Two separate causes:
1. The release had a bug that no check exercised. Our CI tests do not touch the database, and the deploy smoke test never wrote an order.
2. The metrics middleware recorded status codes only for responses that came back normally, so crashes inside a handler were invisible to the error-rate alert.

## Fix
Immediate: rolled back to the previous colour with `rollback.sh` (21 seconds), then stopped the faulty colour so it cannot come back by accident.

Permanent:
1. `deploy.sh` now runs a smoke test on the new colour before switching any traffic: it creates a real order directly on the new container, then deletes it. If it fails, traffic is not switched and the new container is stopped. Re-running the first faulty release: the deploy exited with code 1, `/version` stayed on the previous release, 162 user requests all returned 201 during the attempt, and no `smoke-test` rows were left behind.
2. The metrics middleware now counts unhandled exceptions as 500 (with a unit test that fails without the fix).

## Prevention
1. Smoke test before the switch (described above).
2. Corrected error counting plus the existing `HighErrorRate` alert, verified by a second faulty release that the smoke test does not catch.
3. Limits I want to be upfront about: the smoke test only covers order creation, so it cannot catch a bug elsewhere, which is why the second run reached users; the alert is the safety net, and it still means up to about two minutes of errors. If a deploy is killed halfway, a `smoke-test` row could remain in the table. CI still has no database tests, which would be the next improvement. A canary release, where a small share of traffic goes to the new version first, is a further step that I did not build.

## Interview answer (60 seconds)
In my lab I shipped a release with a database column bug. It passed the health checks and my deploy smoke test, which only called `/version`, so it went live and every order request failed with 500. I rolled back in 21 seconds. While investigating I found that my metrics had recorded no 5xx at all, because unhandled exceptions skipped the counting code, so my error-rate alert was blind to exactly this kind of failure. I fixed the middleware with a test, and added a smoke test that creates a real order on the new version before any traffic is switched. When I replayed the faulty release, the deploy stopped itself and users saw no errors. I also replayed a different bug the smoke test does not cover: it reached users, and the error-rate alert fired after about two and a half minutes, which shows the limits of a smoke test and why I kept the alert as a second layer.
