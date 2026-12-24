# Incident 10: Every order deleted by a DELETE without a WHERE clause

## Summary
A `DELETE FROM orders` without a `WHERE` clause was run on the live database, simulating a common human mistake. The application kept running and accepting new orders, but all existing orders were gone. I restored the data from a backup. This was a simulated drill in my lab, run twice: first without any alert, then with an alert on mass deletion.

## Impact
First run: 86 rows deleted at 04:45:02 UTC. While the data was missing, users saw: old orders returned 404, creating new orders still returned 201, and `/ready` reported ready. Nothing looked wrong from the outside. Data was missing until the restore finished at 04:47:08 UTC. Of those two minutes, almost all were my deliberate wait to see whether any alert would fire; the restore script itself took 2 seconds.

Data loss: the 25 orders created after the last backup were lost (they returned 404 after the restore). Orders created during the incident were kept.

## Detection
First run: nothing. No alert existed for deletions, `alerts active` was empty after two minutes, and every user-facing check stayed green. The signal was available (PostgreSQL's per-table delete counter, exposed by postgres-exporter) but no rule used it.

After adding the `MassDelete` alert (more than 50 rows deleted from `orders` within 2 minutes), the second run showed the alert 17 seconds after the delete.

## Investigation
1. Row count of `orders` was 0 while the API still answered.
2. Reading an old order id returned 404 while creating a new order returned 201: the service was up and the data was gone.
3. The backup directory held a backup with a verified checksum, taken before the accident.

## Root cause
Anything with the application's database credentials could delete the whole table. The application code contains no DELETE statement, yet it connects with a superuser role, so nothing prevented an unfiltered delete. There was also no review step or protection for manual SQL on the live database.

## Fix
Restored with `restore.sh`, which is deliberately cautious:
1. Verifies the backup checksum and refuses to run without one.
2. Takes a safety dump of the current state before touching anything.
3. Restores the backup into a scratch database.
4. Copies the rows into the live database, skipping ids that already exist, so orders created after the accident are not overwritten.

Second run, measured: 61 rows in the backup, 86 rows before the delete, 25 orders created after the backup were lost, and the restore script took 2 seconds. The row count after the final test cleanup was back to 61.

## Prevention
1. `MassDelete` alert, verified in the second run.
2. Restore script that never overwrites newer data and keeps a safety dump.
3. What this drill does not show, stated plainly:
   - Recovery point: in the drill the backup was only 9 seconds old because I created it on purpose. The real schedule is one backup every 6 hours, so in the worst case up to 6 hours of orders can be lost. I did not build point-in-time recovery (continuous WAL archiving), which would reduce this to seconds.
   - Recovery time: the 2 to 3 seconds are for a table of about 60 rows. I did not measure a large table, and real recovery time also includes noticing the problem and deciding what to do.
   - The backups are stored on the same machine as the database, so losing the machine loses both. Copying backups elsewhere is not implemented.
   - The restore test script exists but is not scheduled, so a silently broken backup would only be found when needed.
   - The 50-row threshold only fits this lab; a legitimate bulk cleanup would also fire it.
4. Next steps not built: run the application with a role that has no DELETE privilege, protect manual changes with a transaction and a row-count check, and keep multiple backups off the machine.

## Interview answer (60 seconds)
In my lab I deleted every row of the orders table without a WHERE clause. The API stayed healthy and kept accepting orders, so no health check noticed; only old orders returned 404. I had a verified backup, so I wrote a restore script that checks the checksum, takes a safety dump first, restores into a scratch database and copies missing rows into the live one, so orders created after the accident were not overwritten. I lost the orders created after the last backup. I would be careful about the numbers: my drill backup was seconds old, but my real schedule is every six hours, so the true recovery point is up to six hours, and I did not build point-in-time recovery. I also added an alert on the delete counter, which fired in the second run.
