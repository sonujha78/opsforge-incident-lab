# Incident 01: Nginx returns 502 Bad Gateway

## Summary
Nginx was pointed at the wrong upstream port (8080 instead of 8000) after a simulated bad manual edit. Requests through the proxy failed with 502 while both API containers were healthy. This was a simulated incident in my lab.

## Impact
Requests through Nginx failed for as long as the bad config was active. In the first run that was about 6 minutes (11:05:55 to 11:12:04 UTC), which included a deliberate 2-minute wait to see whether any alert would fire. Only my own test requests were affected.

## Detection
In the first run nothing alerted: all `up` targets stayed at 1 and no alert was active after 2 minutes, because every metric came from inside the API and the requests never reached it. After I added a Blackbox probe that requests `/ready` through Nginx, `NginxProbeFailed` was already firing 100 seconds after the break (11:16:32 to 11:18:12 UTC).

## Investigation
1. Right after the reload my first `curl` still returned 200, and all `up` targets and the dashboard looked healthy, so for a moment nothing seemed wrong.
2. Repeated requests a few seconds later returned `502 502 502 502 502` (five requests, one second apart).
3. The Nginx error log showed `connect() failed (111: Connection refused) while connecting to upstream` with `upstream: "http://172.22.0.4:8080/ready"`, so Nginx was trying port 8080. The probe's own requests (host "nginx") failed the same way as my manual ones.
4. `wget` from inside the Nginx container to `api-blue:8000/health` and `api-green:8000/health` both returned `{"status":"ok"}`, so the API was healthy and the problem was in the proxy config.
5. `upstream.conf` contained `server api-blue:8080;` instead of port 8000.

## Root cause
A manual edit changed the upstream port. `nginx -t` only validates syntax, so it passed and the reload went ahead. The edit also bypassed `deploy.sh`, which has a post-switch smoke test and automatic revert.

## Fix
Restored the upstream from the active colour recorded in `state.env` (`fix.sh`), which uses the same validated switch function as deployments.

## Prevention
1. Added a Blackbox exporter probe through Nginx with a `NginxProbeFailed` alert (1 minute). Breaking it again produced the alert.
2. Process rule: upstream changes go only through `deploy.sh` and `rollback.sh`, never by hand.
3. Lesson: application metrics cannot see failures in front of the application, so there must be an outside-in check.

## Interview answer (60 seconds)
In my lab I simulated a bad Nginx edit that pointed to the wrong port. At first none of my alerts fired, because every metric came from inside the API and the requests never reached it. I confirmed the symptom with repeated requests, found the upstream connection errors in the Nginx error log, and proved the API was healthy by calling it from inside the Nginx container. That narrowed it down to the proxy config. I restored it with my validated switch script, then added a Blackbox probe through Nginx with an alert, and when I broke it again the alert was firing within 100 seconds.
