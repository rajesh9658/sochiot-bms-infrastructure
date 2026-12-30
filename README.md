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
- **Priority 5 — Web Frontend** (`raj967/sochiot-frontend:latest`): React SPA served at `/` through the Nginx gateway.
- **Shared Infrastructure** (`docker-compose.infra.yml`, managed or external): PostgreSQL `16.8-alpine`, MongoDB `8.0.6`, Redis `7.4.2-alpine`, EMQX `5.8.6`.
- **API Gateway** (`nginx:1.27.4-alpine`): Reverse proxy with dynamic DNS resolution (`:8080`/`:8443` or `:80`/`:443`) serving `/` (Frontend), `/api/*`, `/socket.io/`, and `/swagger/`.
- **Swagger UI** (`docker.swagger.io/swaggerapi/swagger-ui:latest`, `swagger` profile): Interactive OpenAPI docs served at `/swagger/` (enabled by default in staging; opt-in via `COMPOSE_PROFILES` in production/on-prem).

---

## Swagger & OpenAPI URLs

1. Open `swagger.env` in the active `SECRETS_DIR` (staging uses `environments/staging/.secrets/swagger.env`). Setup generates a separate Swagger login.
2. For an existing deployment upgrading to form login, run `bash scripts/swagger-auth.sh` and then `docker compose up -d --no-deps swagger-auth swagger-ui nginx`.
3. Open `https://<host>:<NGINX_HTTPS_PORT>/swagger/` and enter `SWAGGER_USERNAME` and `SWAGGER_PASSWORD` on the sign-in page. Sessions expire after eight hours. API calls use their own credentials.
4. To change either credential, edit `swagger.env` and run `docker compose up -d --no-deps --force-recreate swagger-auth`. This ends all active Swagger sessions.

When the `swagger` profile is enabled (default in `staging`):

- **Interactive Swagger UI**: `http://<host>:<NGINX_HTTP_PORT>/swagger/` (or `https://<host>:<NGINX_HTTPS_PORT>/swagger/`)
- **Live OpenAPI JSON Specs**:
  - BMS Backend: `/swagger/specs/bms.json`
  - Config Engine: `/api/config/v1/openapi.json` (and `/swagger/specs/config.json`)
  - Event Engine: `/api/events/v1/openapi.json` (and `/swagger/specs/events.json`)
  - Scheduler Engine: `/api/scheduler/v1/openapi.json` (and `/swagger/specs/scheduler.json`)

Select **BMS Backend (v1)** in the Swagger UI dropdown. The Swagger container serves [gateway/bms.json](gateway/bms.json), a snapshot of `ismartaccess_bms_backend/docs/openapi.yaml`. Refresh this file when the backend contract changes. Use the relative server `/api/v1` and exclude gateway-blocked internal routes.

---

## Prerequisites

- Ubuntu 22.04+ / Linux host (or Docker Desktop for local verification)
- Docker Engine `>= 24.0` and Docker Compose v2 `>= 2.20.0`
- `openssl` (used by `scripts/init-env.sh`)
- Read-only Docker Hub credentials for `raj967/*`

---

## Quick Installation

This walkthrough uses a fresh staging database, managed infrastructure and the full service profile. Run commands in Bash from the repository root. For an existing installation, start with [updating environment files](docs/07-environment-variables.md#existing-installations).

### 1. Clone the repository and sign in to Docker Hub

```bash
git clone https://github.com/rajesh9658/sochiot-bms-infrastructure.git
cd sochiot-bms-infrastructure
docker login
```

### 2. Generate the staging files

```bash
./scripts/setup.sh staging --profiles full
```

Setup creates the root `.env`, service files and TLS certificates under `environments/staging/.secrets/`. It detects the LAN IP. To use a specific hostname, add `--host <hostname>` on the first run. Setup preserves existing files.

### 3. Configure the account and service endpoints

In the root `.env`, confirm `SOCHIOT_ENV=staging`, `COMPOSE_PROFILES=full` and the paths for `SECRETS_DIR` and `CERTS_DIR`. Open the following files under `environments/staging/.secrets/`.

| File | What to set or verify |
|---|---|
| `seed.env` | Set `SUPERADMIN_EMAIL`, `SUPERADMIN_PASSWORD`, `CONFIRM_SUPERADMIN=true` and `SEED_ISSUE_SERVICE_KEYS=true`. Review company, tenant and site details. |
| `bms-backend.env` | Set `FRONTEND_URL` to the UI origin. Review CORS, SMTP and [legacy Sochiot login](docs/07-environment-variables.md#legacy-sochiot-login). |
| `config-engine.env` | Set `MQTT_PUBLIC_HOST` to the address reachable by devices. Check that `MQTT_PORT` matches the published `EMQX_MQTTS_PORT` (default `8883`). Optional: `THIRD_PARTY_OFFLINE_TTL_SEC` controls stale third-party gateway offline sweep TTL. |
| `event-engine.env` | Match `MQTT_INSTALLATION_ID`, `MQTT_TOPIC_PREFIX` and `EVENT_PROJECTION_TOKEN` with Config Engine. For third-party `tp/v1` ingestion, set `THIRD_PARTY_INGEST_ENABLED=true`, `CONFIG_ENGINE_INTERNAL_URL` (e.g. `http://config-api:3101`), and `CONFIG_ENGINE_SERVICE_TOKEN` — omitting either `CONFIG_ENGINE_INTERNAL_*` variable disables third-party online heartbeats and HTTP cold-load projection fallback. |
| `scheduler-engine.env` | Verify `CONFIG_ENGINE_BASE_URL=http://config-api:3101` for the managed stack. |

> **EMQX ACL reminder (`infrastructure/emqx/acl.conf`):** Keep both `svc-event-worker` subscribe rules (`"tp/v1/+/+/#"` and `"$share/event-engine/tp/v1/+/+/#"`) present on every staging and partner deployment so third-party ingestion is authorized.

See the [environment guide](docs/07-environment-variables.md) for shared credentials, optional settings and existing deployments.

### 4. Migrate the database and issue service keys

```bash
./scripts/seed-bms.sh --with-migrations
```

The script starts managed PostgreSQL and Redis, applies BMS migrations, loads RBAC roles and creates the initial administrator and site hierarchy. On a fresh install it writes the issued keys to the four service files. Check the seed summary for all three engines before continuing. See the [seed reference](docs/21-fresh-migration-and-seeding.md) for password requirements and key rotation.

### 5. Validate the configuration

```bash
./scripts/preflight.sh
```

Preflight runs environment validation, checks Compose configuration and checks image availability. Resolve any reported placeholders in the named files and rerun preflight. Investigate registry warnings before deployment.

### 6. Deploy and verify

```bash
docker compose up -d --build
docker compose ps -a
./scripts/health-check.sh
```

Check that enabled APIs and workers are running, migration and bootstrap jobs exited with code 0, and health checks report `READY` or `HEALTHY`. Open `http://<host>:8080/swagger/` to check staging API documentation. For failures, see [troubleshooting](docs/15-troubleshooting.md).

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
docker compose up -d --build frontend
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
