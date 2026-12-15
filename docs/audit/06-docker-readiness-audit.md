# 06 — Docker Readiness Audit

## Per-Image Readiness Analysis

| Proposed Docker Hub Image | Source Dockerfile | Base Image & User | Multi-Stage & Non-Root | Migration Tooling Inside Image | Verified Gaps / Required App Repo Fixes | Readiness |
|---|---|---|---|---|---|---|
| `raj967/sochiot-bms-backend:latest` | `ismartaccess_bms_backend/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage, `prisma` in `dependencies` | **YES** (`npx prisma migrate deploy` works) | 1. Dockerfile `HEALTHCHECK` probes `/health`; Compose overrides to `/ready`.<br>2. `.github/workflows/deploy.yml` targets AWS ECR — developers must build & push `raj967/sochiot-bms-backend:latest` to Docker Hub. | **READY** |
| `raj967/sochiot-config-engine:latest` | `Bms_config_engine/config-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **ONLINE ONLY** (Prisma `7.10.1` CLI present; `schema-engine-linux-musl-openssl-3.0.x` NOT pre-cached, downloads from `binaries.prisma.sh` at runtime) | 1. **BLOCKER**: `config-engine/src/config/env.ts` (`apiEnvSchema`) strips `EMQX_ADMIN_URL`, `EMQX_API_KEY`, `EMQX_API_SECRET`, causing `config-api` to crash in `NODE_ENV=production` (`R-11`). (`config-worker` starts and is healthy.)<br>2. Pre-fetch Prisma `schema-engine` in Dockerfile for air-gapped migrations. | **BLOCKED (config-api in `NODE_ENV=production`)** |
| `raj967/sochiot-device-event-engine:latest` | `Bms_config_engine/device-event-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **YES** (`mongodb` native driver is in `dependencies`, `bootstrap.js` works) | Pushed under `raj967/sochiot-device-event-engine:latest` (matching `docker-compose.release.yml`). Verified live with `event-bootstrap`, `event-api`, `event-worker`, `event-batch-writer`. | **READY** |
| `raj967/sochiot-scheduler-engine:latest` | `Bms_config_engine/scheduler-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **ONLINE ONLY** (Prisma `7.10.1` CLI present; `schema-engine-linux-musl-openssl-3.0.x` NOT pre-cached, downloads from `binaries.prisma.sh` at runtime) | 1. `bms-backend` `service-access.policy.ts` restricts `/api/v1/internal/auth/introspect` to `CONFIG_ENGINE` and `EVENT_ENGINE` (`R-02`).<br>2. Pre-fetch Prisma `schema-engine` in Dockerfile for air-gapped migrations. | **READY (Online; `R-02` app policy pending)** |

---

## Key Dockerfile Observations

1. **Monorepo Build Context (`Bms_config_engine`)**:
   - All three Dockerfiles (`config-engine`, `device-event-engine`, `scheduler-engine`) MUST be built with `Bms_config_engine/` as the Docker build context (`docker build -f config-engine/Dockerfile .`), because they `COPY` root `package.json`, `package-lock.json`, and `contracts/` [VERIFIED].
2. **No Credentials Baked Into Images**:
   - `ismartaccess_bms_backend/.dockerignore` excludes `.env`, `.env.*`, `.git`, `node_modules`, `dist`, `reports` [VERIFIED].
   - `Bms_config_engine/.dockerignore` should be verified during local builds to confirm `.env`, `infra/emqx/dev-certs`, and `node_modules` are excluded [PARTIALLY VERIFIED].
3. **Graceful Shutdown**:
   - All entrypoints run `node ...` directly as PID 1 (no `npm` wrapper swallowing `SIGTERM`), and all register `SIGINT` / `SIGTERM` handlers [VERIFIED].
