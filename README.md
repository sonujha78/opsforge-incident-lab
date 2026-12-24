# OpsForge Incident Lab

[![CI](https://github.com/sonujha78/opsforge-incident-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/sonujha78/opsforge-incident-lab/actions/workflows/ci.yml)
![License](https://img.shields.io/badge/license-MIT-blue)

A production-style DevOps lab: a small order-processing service with infrastructure as code, a CI/CD pipeline with security scanning, zero-downtime blue-green deployments, full observability, and **ten production incidents that I reproduced, diagnosed, fixed and wrote postmortems for**.

> **Honest framing:** this is a personal lab on one machine, not a production system. The incidents are simulated. What is real is the process: every number in this document comes from a command I ran, and every postmortem says what I measured, what I got wrong and what I did not test.

## Why I built this

Most beginner projects stop at "the app is deployed". Real DevOps work starts when something breaks. I wanted to practise the loop that on-call engineers live in: notice, investigate with real tools, fix, then make sure the same failure is detected next time. So for each incident I follow the same rule: **break it first with no alert, see what is missed, add the missing detection, then break it again and measure.**

## What it does

**OrderFlow** is a small service: an API creates orders, a worker processes them from a queue.

| Component | Role |
|---|---|
| API (Python, FastAPI) | Create and search orders, health, readiness, Prometheus metrics |
| Worker (Python) | Takes orders from a Redis queue and completes them |
| PostgreSQL | Stores orders |
| Redis | Queue |
| Nginx | Reverse proxy, HTTPS, blue-green traffic switch |

## Architecture

```mermaid
flowchart LR
    user["Client"] -->|"HTTP 8000 / HTTPS 8443"| nginx["Nginx"]
    subgraph app["Application stack (Docker Compose)"]
        nginx --> blue["api-blue"]
        nginx -.->|"after switch"| green["api-green"]
        blue --> pg[("PostgreSQL")]
        green --> pg
        blue --> redis[("Redis queue")]
        green --> redis
        redis --> worker["Worker"]
        worker --> pg
    end
    subgraph obs["Observability stack"]
        prom["Prometheus"] --> am["Alertmanager"]
        prom --> graf["Grafana"]
        loki["Loki"] --> graf
        alloy["Alloy"] -->|"container logs"| loki
        nodeexp["node-exporter"] --> prom
        bb["Blackbox exporter"] -->|"HTTP and HTTPS probes"| nginx
        bb --> prom
        pgexp["postgres-exporter"] --> prom
        redisexp["redis-exporter"] --> prom
    end
    blue -. "/metrics" .-> prom
    green -. "/metrics" .-> prom
    worker -. "/metrics" .-> prom
    pg --- pgexp
    redis --- redisexp
```

### Tool stack and why

| Area | Tool | Used for |
|---|---|---|
| Containers | Docker, Docker Compose | Services, health checks, log rotation, memory limits |
| Infrastructure as code | Terraform (Docker provider) | Network and volumes, so state survives redeploys |
| Configuration | Ansible, Ansible Vault | Repeatable deploys (second run reports zero changes), encrypted secrets |
| CI/CD | GitHub Actions, GitHub Container Registry | Lint, tests, scans, image build and push |
| Security | Trivy, GitHub push protection, local pre-commit hook | Vulnerability and secret detection |
| Metrics and alerts | Prometheus, Alertmanager, Grafana, exporters | 16 alert rules |
| Logs | Loki, Grafana Alloy | Central search of container logs |
| Load testing | k6 | Measuring latency and throughput |

## CI/CD pipeline

```mermaid
flowchart LR
    dev["git push / pull request"] --> lint["Lint (ruff)"]
    lint --> test["Unit tests (pytest)"]
    test --> fsscan["Trivy: secrets and misconfiguration"]
    fsscan -->|"main branch only"| build["Build image"]
    build --> imgscan["Trivy: image vulnerabilities"]
    imgscan -->|"blocks on HIGH or CRITICAL"| push["Push to GHCR as sha-commit"]
    push --> deploy["ansible-playbook from my machine"]
    deploy --> smoke["Smoke test on the idle colour"]
    smoke -->|"passes"| switch["Nginx switches traffic"]
    smoke -->|"fails"| stop["Traffic not switched, new container stopped"]
```

- Third-party Actions are pinned to full commit SHAs, not tags.
- Deployment runs from my machine, not from a runner attached to the public repository.
- The pipeline really blocked me twice: the image scan found a CVE in the `urllib3` copy bundled inside `pip` (fixed by removing pip from the runtime image) and later one in `starlette` (fixed by upgrading FastAPI and Starlette). Both times the image was not published until it was fixed.

## Blue-green deployment

`deploy.sh` starts the new release on the idle colour, **creates and deletes a real order on it as a smoke test**, and only then reloads Nginx. `rollback.sh` switches back. Measured: during a deployment under continuous requests, 300 of 300 returned 200 (a small local test, not a load test); a rollback took 21 seconds in incident 6.

## The ten incidents

Every incident folder has the break script, the fix script and a `postmortem.md`. All numbers are from my runs.

| # | Incident | What I saw | Alert that now catches it |
|---|---|---|---|
| 1 | [Nginx 502](incidents/01-nginx-502/postmortem.md) | Wrong upstream port: users got 502 while every metric stayed green | Blackbox probe through Nginx, firing within 100 s |
| 2 | [Disk full](incidents/02-disk-full/postmortem.md) | A runaway log filled a data disk to 100% in about a minute, my only disk alert covered `/` | `DataDiskLow` and a predictive alert, firing within 2 minutes |
| 3 | [OOM kill](incidents/03-oom-kill/postmortem.md) | Leaking container killed every ~6 s (exit 137), the restart policy hid it | `OomKillDetected`, 22 s |
| 4 | [DB connections exhausted](incidents/04-db-connections/postmortem.md) | A leaking job held 94 of 100 slots, an API restart then failed with PoolTimeout and 502 | `DbConnectionsHigh`, 41 s, while users still saw 200 |
| 5 | [Slow query](incidents/05-slow-query/postmortem.md) | No index on 400,061 rows: query 13 to 17 ms, throughput about 137 to 153 req/s. With index: 0.17 ms, 555 req/s | `OrdersSearchSlow`, 131 s |
| 6 | [Bad release](incidents/06-bad-release/postmortem.md) | A release with a schema bug passed all health checks: 1,189 requests got 500. Metrics had not counted unhandled errors at all | Deploy smoke test blocks it; `HighErrorRate` caught a bug the smoke test misses in 139 s |
| 7 | [TLS certificate expiry](incidents/07-tls-expiry/postmortem.md) | HTTPS clients failed while plain HTTP looked healthy | `TlsProbeFailed` 80 s, `TlsCertExpiresSoon` 84 s (while still working) |
| 8 | [Queue backlog](incidents/08-queue-backlog/postmortem.md) | 1,288 orders piled up while every user got 201. The backlog metric came from the worker, so it vanished when the worker stopped | Queue depth now read from Redis: 137 s (stopped), 144 s (frozen) |
| 9 | [Leaked secret](incidents/09-leaked-secret/postmortem.md) | GitHub push protection rejected a fake AWS key pair before it reached the repository | Local pre-commit hook (4 patterns) as a second layer |
| 10 | [Accidental data deletion](incidents/10-data-deletion/postmortem.md) | `DELETE` without `WHERE`: API stayed healthy, data was gone. Restore script took 2 s, 25 orders created after the backup were lost | `MassDelete`, 17 s |

## Mistakes I made and fixed

I kept these in the postmortems on purpose, because they taught me the most:

- **A wrong alert threshold:** my first latency alert (100 ms) never fired on a degraded p95 of about 52 ms. I re-measured and moved it to 30 ms.
- **Invalid measurements:** twice an alert from an earlier run was still active, so my timing read "0 seconds". I added clean-start checks and now only accept a run when the failure counter actually increased.
- **Blind metrics:** unhandled exceptions were not counted as 500 responses, and the queue depth came from the process that fails. Both made alerts blind to the failure they were written for.
- **A fix script that declared success without checking.** It now waits until a verified HTTPS request succeeds.
- **A regex hook with a silent bug:** one pattern started with dashes and `grep` read it as an option, so it never matched. My first test did not cover it.
- **A wrong prediction:** I expected a frozen worker to look alive to Prometheus. It stopped answering scrapes and was reported down.

## Limitations (what this lab does not prove)

- Single machine, no high availability. Backups are stored on the same machine as the database.
- Recovery point: the real backup schedule is every 6 hours, so up to 6 hours of orders can be lost. No point-in-time recovery.
- The restore time (2 s) is for a table of about 60 rows.
- Alertmanager has no notification receiver configured: alerts are visible in its UI and API, but nothing is sent to email or chat.
- Alert thresholds are fixed values tuned to this lab's traffic.
- The TLS setup uses a local lab CA, not automatic renewal (a real system would use ACME).
- CI has no database tests, which is why the bad release in incident 6 needed a deploy-time smoke test.
- Terraform state is a local file, not a remote locked backend.
- Alloy reads container logs through the Docker socket, which is close to root-level access on the host.
- The reproduction steps below were written from my own run and **not tested on a clean machine**.

## Repository layout

```text
app/          API, worker, tests, Dockerfile
compose/      application stack and monitoring stack
terraform/    Docker network and volumes
ansible/      playbook, templates, encrypted vault
nginx/        proxy and TLS configuration
monitoring/   prometheus, alertmanager, grafana, loki, alloy, blackbox
scripts/      deploy, rollback, backup, restore, restore test
incidents/    one folder per incident: scripts and postmortem
.githooks/    local pre-commit secret check
.github/      CI workflow
```

## Running it yourself

Requires Linux with Docker, Docker Compose, Terraform, Ansible and OpenSSL.

```bash
git clone https://github.com/sonujha78/opsforge-incident-lab.git
cd opsforge-incident-lab

# 1. Network and volumes
(cd terraform && terraform init && terraform apply)

# 2. Lab CA and certificate (keys are created outside the repository, in ~/opsforge-deploy/tls)
NO_RELOAD=1 incidents/07-tls-expiry/tls.sh init
NO_RELOAD=1 incidents/07-tls-expiry/tls.sh good

# 3. Your own secrets (the vault file in the repository is encrypted with my key; replace it)
cd ansible
openssl rand -hex 24 > .vault_pass && chmod 600 .vault_pass
printf 'vault_postgres_password: "%s"\nvault_grafana_password: "%s"\n' "$(openssl rand -hex 12)" "$(openssl rand -hex 12)" > group_vars/all/vault.yml
ansible-vault encrypt group_vars/all/vault.yml
ansible-galaxy collection install -r requirements.yml

# 4. Deploy (pick an image tag from the Packages page of the repository)
ansible-playbook site.yml -e image_tag=sha-<commit>
curl -s localhost:8000/ready
```

Grafana runs on `localhost:3000` (user `admin`), Prometheus on `9090`, Alertmanager on `9093`. To enable the local secret check: `git config core.hooksPath .githooks`.

## License

MIT
