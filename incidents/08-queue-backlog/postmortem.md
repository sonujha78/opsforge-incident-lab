# Incident 08: Order queue backlog while every user-facing check stays green

## Summary
The worker that processes orders stopped working while the API kept accepting orders. Users received `201 Created` for every request and `/ready` kept reporting ready, but no order was being completed: they piled up in the Redis queue and stayed `pending` in the database. There were no errors anywhere on the user path. This was a simulated incident in my lab, run two ways: stopping the worker container, and freezing the worker process with SIGSTOP.

## Impact
In the first run, with traffic of about 5 orders per second and the worker stopped for about 5 minutes (15:12:34 to 15:17:50 UTC), users received 1,291 successful responses (`201`), the queue grew to 1,288 entries and 1,290 orders were `pending` in the database. In the second run, with the worker stopped for about 2.5 minutes (04:20:27 to 04:22:54 UTC), 566 orders were affected. In both cases the damage was invisible from the outside: customers believed their orders were accepted but nothing was processed.

## Detection
First run:
1. The `WorkerDown` alert fired after 91 seconds (it requires a minute of failed scrapes).
2. `QueueBacklog` never fired, although the queue grew to 1,288 entries, about 25 times its threshold of 50.

Why: the queue depth metric (`worker_queue_depth`) was published by the worker itself. When the worker stopped, the metric disappeared (I confirmed it: present with the worker running, absent 45 seconds after stopping it), so the alert rule had no data to evaluate. The process whose failure creates the backlog was also the only source of the backlog measurement.

After moving the measurement to a Redis exporter that reads the queue length directly from Redis (`redis_key_size` for `orders:queue`), both scenarios were re-tested on clean starts:

| | Worker stopped | Worker frozen (SIGSTOP) |
|---|---|---|
| `WorkerDown` | after 77 s | after 84 s |
| `QueueBacklog` (queue above 50 for 2 minutes) | after 137 s | after 144 s |

## Investigation
1. User-facing checks showed nothing: `201` on every request, `/ready` ready.
2. The queue length in Redis (`LLEN orders:queue`) and the number of `pending` orders in PostgreSQL both kept growing at about the request rate.
3. The worker container was stopped (or frozen), which explained why nothing was being processed.
4. Capacity check done before the test: the worker takes about 0.2 s per order, so one worker handles roughly 5 orders per second, about the same as my test traffic. The queue stayed at 0 under normal traffic.

## Root cause
The system had a single worker and no measurement of the queue that was independent of that worker. The API accepts work asynchronously, so a stalled consumer produces no error at all on the request path.

## Fix
Started (or resumed) the worker. The backlog was worked off at the worker's normal speed: in the second run the queue drained in about 2 minutes (04:22:54 to 04:24:52 UTC), and the pending count went back to 2 (orders created while the check was running). In the first run my fix script gave up after 240 seconds with about 94 entries left; the cause was my script's time limit (a 1,288-entry backlog at 5 per second needs about 258 seconds), not the worker. I raised the limit to 600 seconds.

## Prevention
1. Queue depth now comes from a Redis exporter, independent of the worker, and `QueueBacklog` uses it. Verified in both scenarios.
2. Keep `WorkerDown` as a second signal.
3. What I did not verify, stated plainly: I predicted that a frozen worker would not trigger `WorkerDown`, because the process is alive. That prediction was wrong: the frozen process also stopped answering Prometheus scrapes, so the alert fired after 84 seconds, just like a stopped worker. My explanation is the failed scrape, but I did not look at the `up` value directly. A worker that stays alive and keeps serving metrics while its processing loop is stuck is a different failure that I did not simulate; the queue depth alert would be the signal for that case, but this is untested.
4. Next steps that I did not build: an alert on the age of the oldest pending order, a dead-letter queue, and running more than one worker.

## Interview answer (60 seconds)
In my lab I stopped the order worker while the API kept taking orders. Users got 201 on every request and the readiness check stayed green, but about 1,300 orders piled up unprocessed. The worker-down alert fired, but my queue-backlog alert never did, because the queue depth metric came from the worker itself and vanished when the worker stopped. I confirmed that by checking the metric with the worker running and after stopping it. I moved the measurement to a Redis exporter, so it no longer depends on the thing that fails, and re-tested two cases: a stopped worker and a frozen one. In both cases the backlog alert fired after about two and a half minutes. I also had a wrong prediction: I expected the frozen worker to look alive to Prometheus, but it stopped answering scrapes, so it was reported down like the stopped one.
