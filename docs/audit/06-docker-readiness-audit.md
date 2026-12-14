# 06 — Docker Readiness Audit

## Per-Image Readiness Analysis

| Proposed Docker Hub Image | Source Dockerfile | Base Image & User | Multi-Stage & Non-Root | Migration Tooling Inside Image | Verified Gaps / Required App Repo Fixes | Readiness |
|---|---|---|---|---|---|---|
| `raj967/sochiot-bms-backend:latest` | `ismartaccess_bms_backend/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage, `prisma` in `dependencies` | **YES** (`npx prisma migrate deploy` works) | 1. Dockerfile `HEALTHCHECK` probes `/health`; Compose overrides to `/ready`.<br>2. `.github/workflows/deploy.yml` targets AWS ECR — developers must build & push `raj967/sochiot-bms-backend:latest` to Docker Hub. | **READY** |
| `raj967/sochiot-config-engine:latest` | `Bms_config_engine/config-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **NO** — `prisma` CLI is in `devDependencies` and `runtime` stage uses `npm ci --omit=dev` without copying `node_modules/prisma`. `migrate.js` throws `Could not locate Prisma CLI package`. | **REQUIRED**: Either move `prisma` to `dependencies` in `config-engine/package.json` OR copy `prisma` CLI + its deps into `runtime` stage of `config-engine/Dockerfile` (or run `migrate.js` via `config-engine` image after fix). Also check `CONFIG_ENGINE_SERVICE_TOKEN` auth middleware if `scheduler-engine` calls `/internal/config/v1/*`. | **BLOCKED (Migration CLI missing in image)** |
| `raj967/sochiot-event-engine:latest` | `Bms_config_engine/device-event-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **YES** (`mongodb` native driver is in `dependencies`, `bootstrap.js` works) | **NAMING MISMATCH**: `Bms_config_engine/docker-compose.release.yml` named this `sochiot-device-event-engine`, whereas infrastructure standard is `raj967/sochiot-event-engine:latest`. Tag/push `device-event-engine/Dockerfile` as `raj967/sochiot-event-engine:latest`. Also expose `3203` for `batch-writer` documentation consistency. | **READY (subject to tag alignment)** |
| `raj967/sochiot-scheduler-engine:latest` | `Bms_config_engine/scheduler-engine/Dockerfile` | `node:22-alpine`, `USER node` | Yes, clean multi-stage | **NO** — `prisma` CLI is in `devDependencies` and missing from `runtime` stage. `migrate.js` fails inside container. | **REQUIRED**: Move `prisma` to `dependencies` or copy `node_modules/prisma` into `runtime` stage of `scheduler-engine/Dockerfile`. | **BLOCKED (Migration CLI missing in image)** |

---

## Key Dockerfile Observations

1. **Monorepo Build Context (`Bms_config_engine`)**:
   - All three Dockerfiles (`config-engine`, `device-event-engine`, `scheduler-engine`) MUST be built with `Bms_config_engine/` as the Docker build context (`docker build -f config-engine/Dockerfile .`), because they `COPY` root `package.json`, `package-lock.json`, and `contracts/` [VERIFIED].
2. **No Credentials Baked Into Images**:
   - `ismartaccess_bms_backend/.dockerignore` excludes `.env`, `.env.*`, `.git`, `node_modules`, `dist`, `reports` [VERIFIED].
   - `Bms_config_engine/.dockerignore` should be verified during local builds to confirm `.env`, `infra/emqx/dev-certs`, and `node_modules` are excluded [PARTIALLY VERIFIED].
3. **Graceful Shutdown**:
   - All entrypoints run `node ...` directly as PID 1 (no `npm` wrapper swallowing `SIGTERM`), and all register `SIGINT` / `SIGTERM` handlers [VERIFIED].
