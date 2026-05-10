````markdown
# SwiftDeploy: Multi-Tenant DevOps Sandbox Platform

SwiftDeploy is a production-style DevOps Sandbox Platform built for the HNG Stage 5 DevOps Track.

The platform allows users to:
- Create isolated sandbox environments
- Route traffic dynamically with Nginx
- Monitor health automatically
- Simulate outages and recoveries
- Enforce deployment policies
- Auto-clean expired environments
- Centralize logs and observability

The system behaves like a lightweight internal Heroku combined with chaos engineering tooling.

---

# System Architecture

SwiftDeploy follows a **Dynamic Gateway + Isolated Network Architecture**.

## Architecture Flow

1. User runs `make create`
2. `create_env.sh` receives the request
3. Policy engine validates the deployment
4. A dedicated Docker network is created
5. App container launches inside isolated network
6. Nginx dynamically connects to that network
7. Nginx route config is generated automatically
8. Health monitor starts tracking the environment
9. Cleanup daemon watches TTL expiration
10. Logs are continuously streamed and archived

---

#  Core Components Explained

| Component | Purpose |
| :--- | :--- |
| `create_env.sh` | Creates isolated environments |
| `destroy_env.sh` | Tears down environments safely |
| `simulate_outage.sh` | Chaos engineering & failure simulation |
| `cleanup_daemon.sh` | Auto-destroys expired environments |
| `poller.py` | Health monitoring + status synchronization |
| `policy_check.py` | Deployment governance engine |
| `nginx/` | Dynamic reverse proxy routing |
| `envs/` | Runtime environment state tracking |
| `logs/` | Centralized observability system |
| `Makefile` | CLI control center |

---

#  Final Project Structure

```bash
devops-sandbox/
├── devops_platform/
│   ├── create_env.sh
│   ├── destroy_env.sh
│   ├── cleanup_daemon.sh
│   ├── simulate_outage.sh
│   └── api.py
│
├── monitor/
│   └── poller.py
│
├── policy/
│   ├── policy_check.py
│   └── policy.json
│
├── nginx/
│   ├── nginx.conf
│   └── conf.d/
│
├── logs/
├── envs/
├── Makefile
└── README.md
```

---

#  Detailed Component Breakdown

#  create_env.sh

This script provisions new sandbox environments.

## What It Does

### Step 1 — Accept User Input
```bash
./create_env.sh demo 120
```

Creates:
- Environment name = demo
- TTL = 120 seconds

---

### Step 2 — Generate Unique Environment ID

```bash
ENV_ID="env-$(openssl rand -hex 3)"
```

Example:
```bash
env-b3e5ad
```

Every environment becomes uniquely identifiable.

---

### Step 3 — Run Policy Validation

```bash
python3 policy/policy_check.py "$NAME" "$TTL"
```

The deployment is blocked if:
- TTL exceeds limit
- Name is blocked
- Platform unhealthy
- Active environment limit reached

---

### Step 4 — Create Dedicated Docker Network

```bash
docker network create "$NETWORK_NAME"
```

Each environment gets:
- isolated traffic
- isolated DNS
- isolated containers

This is the major production-grade security feature.

---

### Step 5 — Start Container

```bash
docker run -d \
  --name "$CONTAINER_NAME" \
  --network "$NETWORK_NAME"
```

The application container runs inside its isolated network.

---

### Step 6 — Bridge Nginx Into Sandbox Network

```bash
docker network connect "$NETWORK_NAME" sandbox-nginx
```

Critical fix:
Without this, Nginx cannot resolve container DNS names.

---

### Step 7 — Generate Dynamic Nginx Route

Example generated config:

```nginx
location /env-b3e5ad/ {
    proxy_pass http://env-b3e5ad_app:5000/;
}
```

This enables:
```bash
http://localhost/env-b3e5ad/
```

---

### Step 8 — Reload Nginx

```bash
docker exec sandbox-nginx nginx -s reload
```

Applies new routing live.

---

### Step 9 — Start Log Streaming

```bash
docker logs -f container >> logs/env-id/app.log
```

Enables centralized logging.

---

### Step 10 — Write Environment State File

Example:

```json
{
  "id": "env-b3e5ad",
  "name": "demo",
  "ttl": 120,
  "status": "active"
}
```

Used by:
- poller
- cleanup daemon
- API
- Makefile

---

#  destroy_env.sh

Safely removes environments.

## What It Does

### Stops containers

```bash
docker rm -f
```

---

### Removes dedicated network

```bash
docker network rm
```

---

### Removes nginx config

```bash
rm nginx/conf.d/env-id.conf
```

---

### Reloads nginx

```bash
nginx -s reload
```

---

### Stops log shipper

Kills zombie logging processes safely.

---

### Archives logs

```bash
logs/archived/env-id/
```

---

### Removes state file

Deletes:
```bash
envs/env-id.json
```

---

#  simulate_outage.sh

Chaos engineering engine.

Supports:

| Mode | Action |
| :--- | :--- |
| crash | docker kill |
| pause | docker pause |
| network | disconnect network |
| recover | restore services |
| stress | optional CPU overload |

---

## Example

```bash
make simulate ENV=env-b3e5ad MODE=crash
```

This simulates production failure testing.

---

#  cleanup_daemon.sh

Background automation daemon.

Runs every 60 seconds.

Checks:
```bash
created_at + ttl
```

If expired:
```bash
destroy_env.sh
```

Prevents:
- orphan environments
- memory leaks
- unused containers

---

#  poller.py

Health monitoring engine.

Runs every 30 seconds.

## What It Tracks

- HTTP status
- latency
- health failures
- degraded state

---

## Health Endpoint

```bash
GET /health
```

---

## Auto Status Sync

After failures:
```json
"status": "degraded"
```

After recovery:
```json
"status": "active"
```

---

#  policy_check.py

Production governance engine.

Prevents unsafe deployments.

---

## Validations

### TTL Validation

```json
"max_ttl": 3600
```

---

### Blocked Names

```json
"blocked_names": [
  "prod",
  "production"
]
```

---

### Active Environment Limits

```json
"max_active_envs": 5
```

---

### Platform Health Validation

Checks:
- monitor running
- nginx alive
- docker healthy

---

#  Nginx Dynamic Routing

Nginx acts as:
- reverse proxy
- ingress gateway
- traffic router

Each environment receives:
```bash
/env-id/
```

Dynamic config generation happens automatically.

---

#  Logging System

Each environment has:

```bash
logs/env-id/
```

Includes:
- app.log
- health.log

Destroyed environments move to:
```bash
logs/archived/
```

---

#  Makefile Commands

## Start Platform

```bash
make up
```

Starts:
- nginx
- monitor
- cleanup daemon
- API

---

## Stop Platform

```bash
make down
```

Stops everything safely.

---

## Create Environment

```bash
make create
```

---

## Destroy Environment

```bash
make destroy ENV=env-b3e5ad
```

---

## View Logs

```bash
make logs ENV=env-b3e5ad
```

---

## Health Status

```bash
make health
```

---

## Simulate Outage

```bash
make simulate ENV=env-b3e5ad MODE=crash
```

---

## Wipe Platform

```bash
make clean
```

---

#  Quick Start

## Step 1

```bash
docker compose up -d
```

---

## Step 2

```bash
make up
```

---

## Step 3

```bash
make create
```

---

## Step 4

Visit:

```bash
http://localhost/env-id/
```

---

# 🧪 Full Demo Walkthrough

## Create Environment

```bash
make create
```

---

## Verify Health

```bash
make health
```

---

## View Logs

```bash
make logs ENV=env-id
```

---

## Simulate Failure

```bash
make simulate ENV=env-id MODE=crash
```

---

## Recover

```bash
make simulate ENV=env-id MODE=recover
```

---

## Observe Auto Recovery

```bash
tail -f logs/monitor.log
```

---

## Auto Cleanup

Wait for TTL expiration.

Cleanup daemon destroys expired environment automatically.

---

#  Engineering Challenges Solved

# Nginx DNS Resolution Failure

## Problem

Nginx could not resolve:
```bash
env-id_app
```

---

## Root Cause

Sandbox network isolation prevented DNS visibility.

---

## Fix

Dynamic network bridging:

```bash
docker network connect "$NETWORK_NAME" sandbox-nginx
```

---

# Ghost Endpoint Network Failure

## Problem

Docker networks refused deletion:
```bash
network has active endpoints
```

---

## Fix

Force container removal:

```bash
docker rm -f
```

This removes:
- container
- endpoints
- network bindings

---

#  Security Features

- Isolated Docker networks
- Policy enforcement
- Protected outage simulation
- Dynamic routing
- Auto cleanup
- No hardcoded ports

---

#  3-Minute Video Walkthrough Script

## 0:00 — Introduction
Explain architecture and platform purpose.

---

## 0:30 — Create Environment

```bash
make create
```

Show:
- policy validation
- network creation
- nginx reload

---

## 1:15 — Verify Environment

```bash
make health
```

Show:
```bash
curl http://localhost/env-id/
```

---

## 1:45 — Simulate Failure

```bash
make simulate ENV=id MODE=crash
```

Show:
- degraded state
- 502 error

Recover:
```bash
MODE=recover
```

---

## 2:30 — Explain Deep Networking Fix

Discuss:
- isolated Docker bridges
- nginx DNS issue
- dynamic network bridging solution

---

#  Final Submission Checklist

- [ ] Public GitHub repository
- [ ] README.md completed
- [ ] 3-minute walkthrough video uploaded
- [ ] All scripts executable
- [ ] No secrets committed
- [ ] make up works cleanly
- [ ] make create works
- [ ] make simulate works
- [ ] monitor updates statuses
- [ ] cleanup daemon removes expired environments
- [ ] nginx routes dynamically
- [ ] isolated Docker networks working

---

#  Final Result

SwiftDeploy successfully delivers:
- isolated sandbox orchestration
- dynamic reverse proxying
- health monitoring
- chaos engineering
- policy governance
- automatic cleanup
- centralized observability

This completes the HNG Stage 5 DevOps Sandbox Platform project.
````
