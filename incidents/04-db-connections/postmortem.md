# Incident 04: Database connection slots exhausted by a leaking job

## Summary
A simulated batch job opened PostgreSQL connections and never closed them. In phase 1 it held 94 of the 100 slots (`max_connections=100`) and users were not affected. In phase 2 the leak took every remaining slot while the active API was restarted. The API could not get a connection at startup, so requests through Nginx failed with 502. This was a simulated incident in my lab.

## Impact
Phase 1 (05:18:08 UTC) had no user impact: five status checks returned 200. In phase 2 (05:20:41 UTC) all six checks returned 502 until the leak was removed and the API restarted (ready at 05:22:09 UTC), roughly 1.5 minutes. The Postgres log recorded 217 `too many clients` lines in five minutes.

## Detection
In the first run the dangerous phase 1 produced no alert at all, because Prometheus was not collecting any connection count. The only alert that fired was the Nginx probe, 74 seconds after phase 2 started (its rule waits one minute), which means users had already been affected. After adding postgres-exporter and the `DbConnectionsHigh` alert (more than 80% of slots in use for 30 seconds), a re-run of phase 1 fired the alert 41 seconds after the break, while the user-facing status was still 200.

## Investigation
1. Phase 1: `pg_stat_activity` grouped by `application_name` and state showed `incident04-hog` with 94 idle connections, three idle connections from the real services and my own psql session. Idle connections were the clue: they were open and doing nothing.
2. Phase 2: the API container was in a restart state and its log ended with `PoolTimeout: couldn't get a connection after 5.00 sec` and `Application startup failed. Exiting.`
3. The Postgres log showed `FATAL: sorry, too many clients already`.
4. Running `psql` inside the database container failed with the same error, so I could not even inspect `pg_stat_activity` during the outage. The leaking job and the application use the same superuser role in this lab setup, so the slots that Postgres reserves for superusers did not help.

## Root cause
Nothing limited how many connections a single client could take. The leaking job and the application competed for the same 100 slots under the same role. The application was already running on connections it had opened earlier, so the problem stayed invisible until a restart needed new connections. A restart or a rolling deploy while the pool is exhausted turns a hidden problem into an outage.

## Fix
Removed the leaking containers, which freed the slots, then restarted the API (`fix.sh`). The service returned ready 14 seconds after the fix started (05:21:55 to 05:22:09 UTC). A real fix is to find and repair the code path that does not release connections.

## Prevention
1. Added postgres-exporter, a scrape job and the `DbConnectionsHigh` alert (verified on a clean state, see Detection).
2. Not implemented, but would be the next steps: run batch jobs under a separate role with its own `CONNECTION LIMIT`, put a connection pooler in front of the database, and set an idle-session timeout. Each of these needs testing against the application's pool behaviour first.
3. Lesson: a database can be nearly full for a long time without symptoms, and the symptom appears at the worst moment (restart or deploy). Alert on saturation, not only on failures.

## Interview answer (60 seconds)
In my lab I simulated a batch job that leaked database connections. First it held 94 of 100 slots and nothing alerted, because I was not collecting connection metrics, and users were fine. Then I restarted the API while the leak was active: it could not get a connection, failed at startup, and traffic through Nginx returned 502. Even psql inside the database container could not connect. I found the culprit through `pg_stat_activity` in the earlier phase, grouped by application name, where one client held 94 idle connections. I removed the job and restarted the API, which recovered in 14 seconds. Then I added postgres-exporter and an alert at 80% of the connection limit, and when I re-ran the first phase it fired about 41 seconds in, before any user impact.
