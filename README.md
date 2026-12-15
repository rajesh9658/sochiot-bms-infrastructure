# SochIoT BMS Infrastructure

Centralized, image-only Docker Compose deployment repository for the SochIoT BMS ecosystem (`ismartaccess_bms_backend` and `Bms_config_engine`).

Deployment servers require **only** this repository, Docker, Docker Compose v2 (`>= 2.20.0`), and Docker Hub pull access (or an offline `.tar.gz` image bundle for air-gapped sites) — **no application source code, Node.js, or compilation on servers**.

---

## Supported Environments

| Environment | Purpose | Root Override |
|---|---|---|
| `staging` | Isolated integration & QA testing | `docker-compose.staging.yml` |
| `production` | Hardened public/private production hosting | `docker-compose.production.yml` |
| `onprem` | Customer LAN / intranet & air-gapped sites | `docker-compose.onprem.yml` (+ `docker-compose.offline.yml`) |

---

## Architecture Overview

- **Priority 1 — BMS Backend** (`raj967/sochiot-bms-backend:latest`): Core API, JWT/RBAC, Location/Site hierarchy, Socket.IO, Reports, Telemetry Rollup (`:3001`).
- **Priority 2 — Config Engine** (`raj967/sochiot-config-engine:latest`): Gateway registry, onboarding, templates, releases, MQTT config delivery (`config-api:3101`, `config-worker:3102`).
- **Priority 3 — Event Engine** (`raj967/sochiot-device-event-engine:latest`): MQTT telemetry ingestion, Redis Streams batch writer, MongoDB telemetry API (`event-api:3201`, `event-worker:3202`, `event-batch-writer:3203`).
- **Priority 4 — Scheduler Engine** (`raj967/sochiot-scheduler-engine:latest`): Scheduled rollouts & commands (`scheduler-api:3301`, `scheduler-worker:3302`).
- **Shared Infrastructure** (`docker-compose.infra.yml`, managed or external): PostgreSQL `16.8-alpine`, MongoDB `8.0.6`, Redis `7.4.2-alpine`, EMQX `5.8.6`.
- **API Gateway** (`nginx:1.27.4-alpine`): Reverse proxy with dynamic DNS resolution (`:8080`/`:8443` or `:80`/`:443`).
- **Swagger UI** (`docker.swagger.io/swaggerapi/swagger-ui:latest`, `swagger` profile): Interactive OpenAPI docs served at `/swagger/` (enabled by default in staging; opt-in via `COMPOSE_PROFILES` in production/on-prem).

---

## Swagger & OpenAPI URLs

When the `swagger` profile is enabled (default in `staging`):

- **Interactive Swagger UI**: `http://<host>:<NGINX_HTTP_PORT>/swagger/` (or `https://<host>:<NGINX_HTTPS_PORT>/swagger/`)
- **Live OpenAPI JSON Specs**:
  - Config Engine: `/api/config/v1/openapi.json` (and `/swagger/specs/config.json`)
  - Event Engine: `/api/events/v1/openapi.json` (and `/swagger/specs/events.json`)
  - Scheduler Engine: `/api/scheduler/v1/openapi.json` (and `/swagger/specs/scheduler.json`)

> Note: `ismartaccess_bms_backend` ships static `docs/openapi.yaml` / `docs/swagger.json` in its source repo and does not mount a runtime `/openapi.json` endpoint in its Docker image.

---

## Prerequisites

- Ubuntu 22.04+ / Linux host (or Docker Desktop for local verification)
- Docker Engine `>= 24.0` and Docker Compose v2 `>= 2.20.0`
- `openssl` (used by `scripts/init-env.sh`)
- Read-only Docker Hub credentials for `raj967/*`

---

## Quick Installation

```bash
git clone https://github.com/rajesh9658/sochiot-bms-infrastructure.git
cd sochiot-bms-infrastructure

# Authenticate to Docker Hub (use a read-only Personal Access Token)
docker login

# Initialize environment (staging | production | onprem)
./scripts/setup.sh staging

# Review and replace remaining external coordinates/tokens in secrets directory, then validate:
./scripts/preflight.sh
```

### Starting BMS Backend & Running Fresh Initial Seed (Priority 1)

Set `SUPERADMIN_EMAIL` and `SUPERADMIN_PASSWORD` in `${SECRETS_DIR}/seed.env`, then run migrations + RBAC + SuperAdmin + initial Company/Tenant/Site + Service API Keys in one shot:

```bash
./scripts/seed-bms.sh --with-migrations
./scripts/deploy.sh bms-backend
```

See [docs/21-fresh-migration-and-seeding.md](docs/21-fresh-migration-and-seeding.md) for all env-driven seed options.

### Starting Config Engine (Priority 2)

`./scripts/seed-bms.sh` automatically populates `BMS_SERVICE_TOKEN` in `config-engine.env` when `SEED_ISSUE_SERVICE_KEYS=true`:

```bash
./scripts/preflight.sh
./scripts/deploy.sh config-engine
```

### Starting All Enabled Services

```bash
./scripts/deploy.sh all
```

---

## Everyday Deployment & Image Updates

Once initialized, routine pulls and container recreation work directly with standard Docker Compose:

```bash
# Pull latest images for all enabled profiles and recreate changed containers
docker compose up -d --build

# Explicit equivalent without --build
docker compose up -d --pull always --no-build

# Individual service updates
docker compose up -d --build bms-backend
docker compose up -d --build config-api config-worker
docker compose up -d --build event-api event-worker event-batch-writer
docker compose up -d --build scheduler-api scheduler-worker
```

For digest-tracked updates with automatic pre-update state capture and readiness gating:

```bash
./scripts/update.sh bms-backend
./scripts/update.sh config-engine
./scripts/update.sh all
```

---

## Operations

- **View Logs**: `./scripts/logs.sh bms-backend 200 -f`
- **Run Migrations**:
  - `docker compose run --rm --no-deps bms-migrate`
  - `docker compose run --rm --no-deps config-migrate`
  - `docker compose run --rm --no-deps event-bootstrap`
  - `docker compose run --rm --no-deps scheduler-migrate`
- **Health Check**: `./scripts/health-check.sh`
- **Resource & Disk Report**: `./scripts/ops-report.sh`
- **Backup**: `./scripts/backup.sh`
- **Restore**: `./scripts/restore.sh --backup-dir backups/staging/<timestamp> --target all`
- **Rollback**: `./scripts/rollback.sh bms-backend`

---

## Documentation Index

See [docs/](docs/) for full operational guides (`01-architecture.md` through `20-acceptance-testing.md`) and [docs/audit/](docs/audit/) for the codebase audit.
