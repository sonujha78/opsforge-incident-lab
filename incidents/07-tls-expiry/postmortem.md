# Incident 07: TLS certificate expires

## Summary
The HTTPS endpoint in front of the API started serving an expired certificate. Clients that verify certificates refused to connect, while the plain HTTP endpoint, the existing probe and every other check still reported the service as healthy. This was a simulated incident in my lab: I installed a certificate whose validity had already ended, using a local lab CA. The CA keys are stored outside the repository.

## Impact
Any client that verifies certificates failed: `curl` exited with code 60 and `certificate has expired (10)`. Plain HTTP kept answering 200 during the whole incident. In the first run the bad certificate was in place from 11:54:03 to 11:56:37 UTC (about 2.5 minutes, mostly my deliberate wait to see whether any alert fired).

## Detection
In the first run nothing alerted (no active alerts after 150 seconds). The Blackbox probe I had set up earlier checks plain HTTP, so it saw a healthy service.

After adding a second probe that connects over HTTPS and validates the certificate chain, two alerts were verified on clean starts:
1. `TlsProbeFailed` (probe failing for 1 minute): it appeared 80 seconds after an already-expired certificate was installed. It was the only active alert.
2. `TlsCertExpiresSoon` (fewer than 14 days left): it appeared 84 seconds after installing a certificate valid for 3 more days. At that time HTTPS still returned 200 and `TlsProbeFailed` was not active, so the warning came while the service was still working.

## Investigation
1. HTTPS with verification failed with `certificate has expired (10)`, plain HTTP returned 200: the problem was limited to the TLS layer.
2. `openssl s_client` showed `notAfter` in the past and `Verify return code: 10 (certificate has expired)`.
3. `openssl verify` on the certificate file gave the same error, and `openssl x509 -checkend 0` reported it as expired, so the file itself was at fault and not the proxy or the application.

## Root cause
Nothing renewed or monitored the certificate. A certificate has a fixed lifetime, and nothing in my setup warned about its approaching end or checked the HTTPS path. The existing health checks all used plain HTTP.

## Fix
Issued a new 90-day certificate and reloaded Nginx. My first version of the fix script then reported success without checking anything, and in the first run a client check right after the reload still showed the expired certificate, although the host file, the container file (same inode) and `s_client` all showed the new one. My best explanation is that the check ran while the old worker processes were still handling connections after a graceful reload, but I did not isolate this. The script now waits until an HTTPS request with certificate verification succeeds, and in both later runs it reported `FIX verified` within one second.

## Prevention
1. HTTPS probe with certificate validation and the `TlsProbeFailed` alert (critical).
2. `TlsCertExpiresSoon` warning 14 days before expiry, based on the expiry time of the certificate the probe sees.
3. A fix is only done when the endpoint is verified from the client side, not when the command finishes.
4. Not built: in a real system certificates are renewed automatically (for example with an ACME client such as Let's Encrypt), and the 14-day alert is the safety net if renewal silently breaks. My lab CA and manual issuing script only simulate this.

## Interview answer (60 seconds)
In my lab I simulated an expired TLS certificate. Clients that verify certificates failed with an expiry error while plain HTTP and my existing probe stayed green, so nothing alerted at first. I diagnosed it with `openssl s_client`, which showed the expiry date and verify code, and `openssl verify` on the file. Then I added an HTTPS probe with certificate validation and two alerts: a critical one when the probe fails, which fired in about 80 seconds, and a warning 14 days before expiry, which fired while the service was still working. I also fixed my own fix script, which had declared success without checking; it now waits until a verified HTTPS request works. In a real system I would renew automatically with ACME and keep the expiry alert as the safety net.
