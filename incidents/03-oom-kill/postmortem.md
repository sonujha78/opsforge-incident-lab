# Incident 03: Memory leak gets a container OOM-killed (exit 137)

## Summary
A simulated leaking service allocated memory without ever releasing it inside a container limited to 64 MiB. Each time it reached the limit the kernel killed it (exit code 137) and Docker's restart policy started it again, producing a kill-and-restart loop. This was a simulated incident in my lab, in a separate container; the real api and worker were not touched.

## Impact
The leaking container was killed about every 6 seconds (three restarts had already happened 20 seconds after the break). The real services stayed healthy: no alert was active during the first run, including the Nginx probe. In a real service every kill would drop in-flight requests, and the restart loop would cause repeated short outages. Duration of the first run: 1 minute 26 seconds (04:50:05 to 04:51:31 UTC).

## Detection
In the first run nothing alerted. The metric already existed (`node_vmstat_oom_kill`, a host-wide counter of kills since boot, at 677 before the test) but no rule used it. The restart policy also hid the problem: in 4 of 5 samples taken seconds apart the container showed `Status=running`. After adding the `OomKillDetected` alert, a re-run showed the alert about 22 seconds after the break (polled every 2 seconds). It took three attempts to get a valid measurement. The first was invalid because kills from the earlier run were still inside the 5-minute window. The second was invalid too: an alert from the earlier run was still active in Alertmanager, so my script saw it at 0 seconds and removed the container before it was killed again (the kill counter stayed at 694). For the third attempt I waited until there were no recent kills and no active alert, and accepted the result only if the kill counter increased.

## Investigation
1. `docker inspect` showed `OOMKilled=true`, `ExitCode=137`, `Limit=67108864` (64 MiB) and a `RestartCount` that kept rising.
2. `docker events` showed an `oom` event followed by `die` with `exitCode=137` every time, with `execDuration=5`: each run lasted about 5 seconds before being killed.
3. The container logs (also in Loki) showed `allocated N MB` growing in steps of 5 MB, so memory climbed steadily.
4. The kernel log showed `Memory cgroup out of memory: Killed process ... (python)` with `anon-rss:65008kB` and `constraint=CONSTRAINT_MEMCG`: the kill came from the container's own memory limit, not from the host running out of memory.
5. `dmesg -T` printed a wrong wall-clock date, so I used the Docker events timestamps for timing.

## Root cause
The simulated code kept appending 5 MB blocks to a list and never freed them, while the cgroup limit was 64 MiB. The limit did its job: only the process inside that container was killed and the host was never at risk. The restart policy made the failure look like a healthy, running container.

## Fix
Removed the leaking container, which is the equivalent of rolling back the faulty release, and confirmed the real service still answered ready. A real fix would be to find and patch the leak. Raising the limit would only delay the kill.

## Prevention
1. Added `OomKillDetected` (`increase(node_vmstat_oom_kill[5m]) > 0`, critical). Verified on a clean window.
2. Keep a memory limit on every container: it is what limited the damage here.
3. Known limits of this alert: the counter is host-wide, so it does not say which container was killed (I find that with `docker events` and `docker inspect`), and it only fires after the kill. A memory-usage-versus-limit alert would warn earlier. That is a possible next improvement and is not implemented.

## Interview answer (60 seconds)
In my lab I simulated a leaking service in a container with a 64 MiB limit. It was killed with exit code 137 every few seconds and Docker kept restarting it, so a simple "is it running?" check often said yes. I confirmed the cause with `docker inspect` (`OOMKilled=true`), `docker events` and the kernel log, which showed the container's own memory cgroup limit had triggered the kill, not the host. I removed the faulty container, then added an alert on the kernel OOM-kill counter. My first two verifications were invalid, because old kills and a stale alert were still around, so I waited until both were clear and only accepted a run where the kill counter increased. In that run the alert appeared about 22 seconds after the break.
