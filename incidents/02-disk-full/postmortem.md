# Incident 02: Data disk fills up because of runaway debug logging

## Summary
A service with debug logging left on appended roughly 8 MB per second to a file on the data disk until the filesystem reached 100%. This was a simulated incident in my lab, using a separate 300 MB loop-mounted disk so the real root filesystem was never at risk.

## Impact
The data disk had 0 bytes available after about a minute. Anything writing to it (a database, uploads, new log files) would have started failing. In the first run the disk was full within the 60-second check, and the incident lasted about 1 minute 40 seconds (15:27:10 to 15:28:50 UTC).

## Detection
In the first run nothing alerted. The metric existed (Prometheus was already collecting `node_filesystem_avail_bytes` for this mount, 255,614,976 bytes at the start), but my only disk alert watched the root filesystem (`/`), so a full data disk was invisible. After adding two alerts for the data disk, the second run showed both `DataDiskLow` and `DataDiskFillingFast` active within 2 minutes of the break (15:36:50 UTC).

## Investigation
1. `df -h /mnt/opsforge-data` showed 259M used, 0 available, 100%.
2. `du -xh --max-depth=2 /mnt/opsforge-data` showed all the usage in `/mnt/opsforge-data/app` (259M). `du` also printed a permission error for `lost+found`, which is normal and unrelated.
3. Inspecting the mounts of every running container showed that `/incident02-debug-logger` was the one mounting this disk.
4. Listing the directory showed a single file, `debug.log`, of 258 MB.

## Root cause
A service wrote unbounded debug output to a file on a data volume. Docker's `json-file` log rotation (already configured for the stack) only limits what containers print to stdout and stderr, so it does not protect a file that an application writes itself. There was no rotation, no size limit and no alert on that volume.

## Fix
Stopped the writer first, then deleted the file. Order matters: deleting a file that a process still has open does not free the space until the process closes it. After the fix the disk was at 156K used, 244M available.

## Prevention
1. Added `DataDiskLow` (less than 15% free for 1 minute) and `DataDiskFillingFast` (`predict_linear` forecasts less than zero free space within an hour). Re-running the break fired both.
2. Application logs should go to stdout so Docker's rotation applies, or the application needs its own rotation with a maximum size.
3. Lesson: an alert on one mount point says nothing about the others. Every volume that holds data needs its own capacity alert.

## Interview answer (60 seconds)
In my lab I simulated a service with debug logging left on, filling a separate data disk. Nothing alerted at first, because Prometheus had the metric but my only disk alert covered the root filesystem. I used `df` to confirm the disk was full, `du` to find the directory, and inspected container mounts to find the process writing to it. I stopped the writer before deleting the file, because space is not freed while a process holds the file open. Then I added a low-space alert and a predictive `predict_linear` alert for the data disk, and when I broke it again both fired within two minutes.
