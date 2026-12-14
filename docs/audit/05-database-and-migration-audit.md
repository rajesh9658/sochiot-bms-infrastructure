# 05 — Database and Migration Audit

## 1. Database Ownership Matrix

| Engine / Store | Database / Schema | Owning Service | Permitted Readers / Writers | Version Compatibility | Status |
|---|---|---|---|---|---|
| PostgreSQL (`16.8-alpine`) | `bms_db` (`public` schema) | `bms-backend` | `bms_user` (owner of `bms_db`) | `postgres:16` in `ismartaccess_bms_backend/docker-compose.yml`; `16.8` in `Bms_config_engine/README.md` (`postgres:18-alpine` also in `Bms_config_engine/docker-compose.yml`) -> **Pin `postgres:16.8-alpine`** for 100% compatibility and standard `/var/lib/postgresql/data` volume path | VERIFIED |
| PostgreSQL (`16.8-alpine`) | `config_engine` DB, `config_engine` schema | `config-engine` (`config-api`, `config-worker`, `config-migrate`) | `config_engine` role (`PUBLIC` revoked) | Prisma `7.10.1` + `@prisma/adapter-pg` | VERIFIED |
| PostgreSQL (`16.8-alpine`) | `scheduler_engine` DB, `scheduler_engine` schema | `scheduler-engine` (`scheduler-api`, `scheduler-worker`, `scheduler-migrate`) | `scheduler_engine` (`NOSUPERUSER NOCREATEDB NOCREATEROLE`, `PUBLIC` revoked) | Prisma `7.10.1` + `@prisma/adapter-pg` | VERIFIED |
| MongoDB (`8.0.6`) | `device_events` DB (`gateway_registry`, `release_decoders`, `applied_release_evidence`, `telemetry_events`, `pending_telemetry`, `telemetry_quarantine`, `telemetry_feed`, `telemetry_feed_counters`) | `device-event-engine` (`event-api`, `event-worker`, `event-batch-writer`, `event-bootstrap`) | Write: `event_engine` (`readWrite` on `device_events`); Read-only: `bms_readonly` (`read` on `device_events` / legacy `isa_db`) | `mongo:8.0.6`; single-node replica set required ONLY if `EVENT_WORKER_ENABLE_FEED=true` | VERIFIED |
| Redis (`7.4.2-alpine`) | DB `0` (namespaced `bms:*` keys + Socket.IO pub/sub + Event Streams) | Shared cache/stream | `bms-backend`, `event-api`, `event-worker`, `event-batch-writer` | `redis:7-alpine`, `--appendonly yes --appendfsync everysec --maxmemory-policy noeviction` | VERIFIED |

---

## 2. Migration & Bootstrap Audit

### A. `bms-backend` (`ismartaccess_bms_backend`)
- **Tooling**: Prisma `^7.8.0` (`prisma` is in `dependencies`, `prisma.config.ts` points to `prisma/schema` and `prisma/migrations`).
- **Docker Image Readiness**: `ismartaccess_bms_backend/Dockerfile` copies `prisma/` and `prisma.config.ts` and installs `prisma` CLI in production `node_modules`. `npx prisma migrate deploy` works inside the image [VERIFIED].
- **Initial Seed / Bootstrap**:
  - `npm run rbac:deploy` (`src/modules/rbac/rbac.deploy.ts`) seeds RBAC catalog and predefined roles.
  - `npm run create-superadmin` (`scripts/rbac/create-superadmin.ts`) creates initial `SUPER_ADMIN` user (`--confirm` or `CONFIRM_SUPERADMIN=true` required in non-local `NODE_ENV`).
  - Service API keys (`CONFIG_ENGINE`, `EVENT_ENGINE`, `SCHEDULER_ENGINE`) are stored as SHA-256 hashes in `api_keys` table via `ApiKeyService` [VERIFIED].

### B. `config-engine` (`Bms_config_engine/config-engine`)
- **Tooling**: Prisma `^7.10.1` (`prisma` is in `devDependencies`!), 15 ordered migrations (`001_config_registry` through `015_pre_provisioned_hardware_registry`) in `config-engine/prisma/migrations`.
- **Entry Point**: `node config-engine/dist/infra/db/migrate.js` executes `node_modules/prisma/build/index.js migrate deploy` and verifies 39 baseline tables in `config_engine` schema [VERIFIED].
- **BLOCKER / DEFECT IN IMAGE**: `config-engine/Dockerfile` uses `npm ci --omit=dev` and does NOT copy `node_modules/prisma` from `builder`. Running `node config-engine/dist/infra/db/migrate.js` inside the built image fails unless `prisma` is installed/copied in `runtime` [VERIFIED — see `06-docker-readiness-audit.md`].

### C. `scheduler-engine` (`Bms_config_engine/scheduler-engine`)
- **Tooling**: Prisma `^7.10.1` (`prisma` is in `devDependencies`!), 3 ordered migrations (`001_scheduler_foundation`, `002_occurrences`, `003_run_lifecycle`).
- **Entry Point**: `node scheduler-engine/dist/infra/db/migrate.js` executes `node_modules/prisma/build/index.js migrate deploy` and verifies `scheduler_engine` schema [VERIFIED].
- **BLOCKER / DEFECT IN IMAGE**: Same missing `prisma` CLI in runtime stage of `scheduler-engine/Dockerfile` [VERIFIED].

### D. `device-event-engine` (`Bms_config_engine/device-event-engine`)
- **Tooling**: Native `mongodb` driver `^6.15.0` (no Prisma).
- **Entry Point**: `node device-event-engine/dist/infra/mongo/bootstrap.js` uses `MONGODB_ADMIN_URI` (or `MONGODB_URI`) to create/update `$jsonSchema` strict validators and indexes on `device_events` collections idempotently [VERIFIED].

---

## 3. Rollback & Safety Rules
- Never run `prisma migrate dev`, `prisma migrate reset`, or destructive seeds in staging/production.
- Prisma Migrate does not auto-downgrade applied SQL migrations (`_prisma_migrations`). Application rollbacks must verify backward schema compatibility before redeploying an older image tag/digest.
- Always take a consistent `pg_dump` / `mongodump` backup before running migrations in production.
