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

# Copy all .env files from *.env.example, detect host LAN IP, and generate secrets/certs:
./scripts/setup.sh staging --profiles full
```

To copy all `.env` files explicitly (without running host OS/Docker prerequisite checks), use:

```bash
# Recommended: copy templates + auto-generate random passwords, TLS certs, and LAN IP
./scripts/copy-envs.sh staging --profiles full

# Or raw 1-to-1 copy from every *.env.example (keeps CHANGE_ME_* placeholders)
./scripts/copy-envs.sh staging --raw
```

---

## Simplified Environment Files (Users vs Maintainers)

All active `.env` files are gitignored. One script copies every template from `*.env.example` into two places:

| Role | Files Created | Who Edits It | Purpose |
|---|---|---|---|
| **Compose Controller (User & Maintainer)** | `.env` *(from `.env.example` / `environments/<env>/.env.example`)* | Auto-populated (`setup.sh` / `copy-envs.sh`); edit only for custom domain/ports/profiles | Selects environment, profiles (`COMPOSE_PROFILES`), ports (`8080`/`8443`/`8883`), and detected `NGINX_SERVER_NAME` |
| **Initial Admin Seed (User / QA / Maintainer)** | `${SECRETS_DIR}/seed.env` *(from `services/bms-backend/seed.env.example`)* | **Edit `SUPERADMIN_EMAIL` & `SUPERADMIN_PASSWORD`** | Seeds SuperAdmin, org/site hierarchy, and auto-issues service API keys via `seed-bms.sh` |
| **Core BMS Runtime (Maintainer / Frontend UI)** | `${SECRETS_DIR}/bms-backend.env` *(from `services/bms-backend/.env.example`)* | Auto-wired; edit `FRONTEND_URL`, `ALLOWED_ORIGINS`, or `SMTP_*` if connecting UI/email | BMS Postgres/Mongo/Redis, JWT, CORS, and legacy config |
| **Config Engine (Maintainer / Hardware)** | `${SECRETS_DIR}/config-engine.env` *(from `services/config-engine/.env.example`)* | Auto-wired (`MQTT_PUBLIC_HOST` uses detected IP); pass `--host` for a custom domain | Postgres, EMQX admin/MQTT, onboarding, `BMS_SERVICE_TOKEN` |
| **Event Engine (Auto-wired)** | `${SECRETS_DIR}/event-engine.env` *(from `services/event-engine/.env.example`)* | Auto-wired by `copy-envs.sh` & `seed-bms.sh` | MongoDB, Redis Streams, EMQX, `BMS_SERVICE_TOKEN` |
| **Scheduler Engine (Auto-wired)** | `${SECRETS_DIR}/scheduler-engine.env` *(from `services/scheduler-engine/.env.example`)* | Auto-wired by `copy-envs.sh` & `seed-bms.sh` | Postgres `scheduler_engine` schema & tokens |
| **Shared DBs & EMQX (Maintainer)** | `${SECRETS_DIR}/infra.env` & `emqx/bootstrap-*` *(from `infrastructure/`)* | Auto-generated random passwords; customize only if integrating external infra | Postgres roles, Mongo root/service users, Redis & EMQX credentials |

**What each person actually touches:**
- **Local Developer / QA (User)**: Run `./scripts/setup.sh staging --profiles full` (auto-detects your LAN IP for `NGINX_SERVER_NAME` and `MQTT_PUBLIC_HOST`, and generates all DB/JWT/MQTT secrets). Set `SUPERADMIN_EMAIL` and `SUPERADMIN_PASSWORD` in `environments/staging/.secrets/seed.env`, then run `./scripts/seed-bms.sh --with-migrations --rotate-service-keys`.
- **Production / On-Prem Maintainer**: Pass your public or LAN hostname cleanly with `./scripts/setup.sh production --host api.bms.sochiot.com --profiles full`, replace self-signed certs in `${CERTS_DIR}` with CA-signed certificates, configure `FRONTEND_URL`/`SMTP_*` in `bms-backend.env`, and run `./scripts/preflight.sh`.

```bash
# Validate everything before deploying (fails if any CHANGE_ME placeholder remains):
./scripts/preflight.sh
```

### First-Time Database Migration & Initial Seed (Required Before First Start)

On a fresh database, you **must** seed RBAC permissions/roles, the SuperAdmin account, the initial organization/site hierarchy, and service-to-service API keys before starting the services cleanly:

1. Edit `${SECRETS_DIR}/seed.env` (created from [services/bms-backend/seed.env.example](services/bms-backend/seed.env.example)) and set:
   - `SUPERADMIN_EMAIL` (your login email)
   - `SUPERADMIN_PASSWORD` (at least 8 characters with uppercase, lowercase, digit, and special character from `!@#$%^&*()`)
   - `CONFIRM_SUPERADMIN=true`
   - Optional: customize `SEED_COMPANY_*`, `SEED_TENANT_*`, `SEED_SITE_NAME`, or `SEED_ADMIN_*` / `SEED_MANAGER_*` / `SEED_OPERATOR_*` / `SEED_VIEWER_*`
2. Run the one-command migration + seed runner:
   ```bash
   ./scripts/seed-bms.sh --with-migrations
   ```
   This idempotent script automatically:
   - Starts managed `postgres` & `redis` (and initializes DB roles)
   - Runs `bms-migrate` (`prisma migrate deploy` across all BMS migrations)
   - Deploys the full RBAC permission registry & 15 predefined roles
   - Creates `Company` -> `Tenant` -> `Zone` -> `TenantArea` -> `Site` + `SUPER_ADMIN` user (and any optional role users)
   - When `SEED_ISSUE_SERVICE_KEYS=true`, issues `CONFIG_ENGINE`, `EVENT_ENGINE`, and `SCHEDULER_ENGINE` API keys and writes them directly into `config-engine.env`, `event-engine.env`, `scheduler-engine.env`, and `bms-backend.env`
3. Validate and deploy BMS Backend -> Config Engine -> remaining enabled services:
   ```bash
   ./scripts/preflight.sh
   ./scripts/deploy.sh all
   ```

See [docs/21-fresh-migration-and-seeding.md](docs/21-fresh-migration-and-seeding.md) for the complete seed variable reference and `--rotate-service-keys` usage.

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

- **First Installation**: [docs/03-first-installation.md](docs/03-first-installation.md)
- **Fresh Migration & Env-Driven Seeding**: [docs/21-fresh-migration-and-seeding.md](docs/21-fresh-migration-and-seeding.md)
- **Environment Variables Reference**: [docs/07-environment-variables.md](docs/07-environment-variables.md)
- **Architecture & Service Dependencies**: [docs/01-architecture.md](docs/01-architecture.md), [docs/19-service-dependencies.md](docs/19-service-dependencies.md)
- **Nginx & Routing**: [docs/11-nginx-and-routing.md](docs/11-nginx-and-routing.md)
- **All Operational Guides**: [docs/](docs/) (`01-architecture.md` through `21-fresh-migration-and-seeding.md`)
- **Codebase & Readiness Audit**: [docs/audit/](docs/audit/)
