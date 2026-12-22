# Incident 01: Nginx returns 502 Bad Gateway

## Summary
Nginx was pointed at the wrong upstream port after a manual edit, so every request through the proxy returned 502 while the API containers were healthy. This was a simulated incident in my lab.

## Impact
All user traffic through Nginx failed. Duration of the first run (break to fix): TODO (fill in from your noted times, for example "6 minutes").

## Detection
It was not detected by any alert. The API's own metrics showed no errors because requests never reached it, and all `up` targets stayed at 1. I found it by manually testing the endpoint and reading the Nginx logs.

## Investigation
1. `curl -i localhost:8000/ready` returned 502.
2. `up` metrics and the dashboard looked normal, so the failure was in front of the API.
3. Nginx logs (also visible in Loki) showed `connect() failed (111: Connection refused) while connecting to upstream` with port 8080.
4. From inside the Nginx container, `wget` to `api-blue:8000/health` worked, so the API was healthy.
5. `upstream.conf` contained port 8080 instead of 8000.

What I checked first that turned out to be a dead end: TODO (write one honest line, for example "I looked at the API logs first and found nothing").

## Root cause
A manual edit changed the upstream port. `nginx -t` only validates syntax, so it passed and the reload went ahead. The edit also bypassed `deploy.sh`, which has a post-switch smoke test and automatic revert.

## Fix
Restored the upstream from the recorded active colour in `state.env` (`fix.sh`), which uses the same validated switch function as deployments. Service returned 200 immediately.

## Prevention
1. Added a Blackbox exporter probe that requests `/ready` through Nginx like a user would, with a `NginxProbeFailed` alert after 1 minute. Re-running the break produced the alert.
2. Process rule: upstream changes only go through `deploy.sh` and `rollback.sh`, never by editing the file by hand.
3. Lesson: application metrics cannot see failures in front of the application, so there must be an outside-in check.

## Interview answer (60 seconds)
In my lab I simulated a bad Nginx edit that pointed to the wrong port. Users got 502s but none of my alerts fired, because my metrics came from inside the API. I found it with the proxy logs in Loki and by testing the API from inside the Nginx container, which proved the backend was healthy and the config was wrong. I fixed it using my validated switch script, then added a Blackbox probe through Nginx with an alert, and re-ran the break to confirm it now alerts within about two minutes. TODO (add your real time-to-detect from step 6)
