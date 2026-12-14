# 02 — Service Dependency Matrix

## Application-to-Infrastructure Dependencies

| Service / Process | PostgreSQL | MongoDB | Redis | EMQX (MQTT/Admin) | RabbitMQ | Status |
|---|---|---|---|---|---|---|
| `bms-backend` (`PROCESS_ROLE=all`) | **Required** (`bms_db`, `public` schema, Prisma 7.8) — `ismartaccess_bms_backend/src/index.ts:34` | **Required at boot** (Read-Only via Mongoose `connectMongo()`) — `ismartaccess_bms_backend/src/index.ts:33`, `src/config/mongo.ts` | **Required at boot** (`redis.ping()` + JWT blacklist fail-closed + Socket.IO adapter + locks) — `src/index.ts:38`, `src/config/redis.ts` | None directly | **Optional at runtime** (`RABBITMQ_CONSUMER_ENABLED` defaults `false` in `production`), **URL string required by Zod** — `src/index.ts:71`, `src/config/env.ts:50` | VERIFIED |
| `config-api` | **Required** (`config_engine` DB & schema) — `config-engine/src/api/index.ts:12` | None | None | **Required in prod** (`EMQX_ADMIN_URL`, `EMQX_API_KEY`, `EMQX_API_SECRET`) — `config-engine/src/infra/credentials/factory.ts:24-37` | None | VERIFIED |
| `config-worker` | **Required** (`config_engine` DB & schema) — `config-engine/src/worker/index.ts:11` | None | None | **Required** (`MQTT_BROKER_URL=mqtts://emqx:8884` + `EMQX_ADMIN_URL`) — `config-engine/src/config/env.ts:62` | None | VERIFIED |
| `event-api` | None | **Required** (`device_events` DB) — `device-event-engine/src/api/index.ts:11` | **Optional** (`REDIS_URL` for `EventCacheStore`; falls back to in-memory) — `src/api/index.ts:14` | None | None | VERIFIED |
| `event-worker` | None | **Required** (`device_events` DB; replica set required only if `EVENT_WORKER_ENABLE_FEED=true`) — `src/worker/index.ts:7-16` | **Required if `EVENT_STREAM_ENABLED=true`** (`REDIS_URL`) — `src/worker/runtime.ts:76` | **Required** (`MQTT_BROKER_URL=mqtts://emqx:8884`) — `src/config/env.ts:48` | None | VERIFIED |
| `event-batch-writer` | None | **Required** (`device_events` DB) — `src/worker/batch-writer.ts:205` | **Required** (`REDIS_URL` Streams consumer group) — `src/config/env.ts:91` | None | None | VERIFIED |
| `scheduler-api` | **Required** (`scheduler_engine` DB & schema, isolated role) — `scheduler-engine/src/api/index.ts:10` | None | None | None | None | VERIFIED |
| `scheduler-worker` | **Required** (`scheduler_engine` DB & schema) — `scheduler-engine/src/worker/index.ts:7` | None | None | None | None | VERIFIED |

---

## Service-to-Service HTTP Contracts

| Caller | Target | Base URL Env Var | Endpoints Called | Auth Mechanism | Status |
|---|---|---|---|---|---|
| `config-api` & `config-worker` | `bms-backend` | `BMS_AUTH_BASE_URL` (`http://bms-backend:3001`), `BMS_LOCATION_BASE_URL` (`http://bms-backend:3001/api/v1`) | `POST /api/v1/internal/auth/introspect`, `GET /health`, `GET /api/v1/sites/:siteId`, `GET /api/v1/sites/:siteId/assets` | `X-API-Key: <BMS_SERVICE_TOKEN>` (`CONFIG_ENGINE` identity) | VERIFIED (`config-engine/src/infra/bms/http-adapter.ts`) |
| `config-api` & `config-worker` | `event-api` | `EVENT_ENGINE_INTERNAL_URL` (`http://event-api:3201`) | `POST /internal/events/v1/cache-invalidate`, `POST /internal/events/v1/config-projections` | `Authorization: Bearer <EVENT_PROJECTION_TOKEN>` | VERIFIED (`config-engine/src/api/app.ts:179`, `worker/projection-outbox.ts`) |
| `event-api` | `bms-backend` | `BMS_AUTH_BASE_URL`, `BMS_LOCATION_BASE_URL` | `POST /api/v1/internal/auth/introspect`, `GET /api/v1/sites/:siteId` | `X-API-Key: <BMS_SERVICE_TOKEN>` (`EVENT_ENGINE` identity) | VERIFIED (`device-event-engine/src/api/authorization.ts`) |
| `event-worker` | `config-api` | `CONFIG_ENGINE_INTERNAL_URL` (`http://config-api:3101`) | `GET /internal/config/v1/hardware/:hardwareId/mapping`, `POST /internal/config/v1/hardware/:hardwareId/replay-ack` | `Authorization: Bearer <CONFIG_ENGINE_SERVICE_TOKEN>` | VERIFIED (`device-event-engine/src/modules/projections/mapping-cache.ts`, `config-engine/src/api/routes/internal.routes.ts`) |
| `scheduler-api` & `scheduler-worker` | `bms-backend` | `BMS_AUTH_BASE_URL`, `BMS_LOCATION_BASE_URL` | `POST /api/v1/internal/auth/introspect`, `GET /api/v1/sites/:siteId` | `X-API-Key: <BMS_SERVICE_TOKEN>` | PARTIALLY VERIFIED — `ismartaccess_bms_backend/src/modules/service-auth/service-access.policy.ts:49` & `auth.controller.ts:139` currently allow only `['CONFIG_ENGINE', 'EVENT_ENGINE']` on `/api/v1/internal/auth/introspect`, NOT `'SCHEDULER_ENGINE'`! |
| `scheduler-api` & `scheduler-worker` | `config-api` | `CONFIG_ENGINE_BASE_URL` (`http://config-api:3101`) | `POST /internal/config/v1/scheduled-rollouts`, `POST /internal/config/v1/scheduled-commands`, `GET /api/config/v1/...` | `X-API-Key` or `Authorization: Bearer <CONFIG_ENGINE_SERVICE_TOKEN>` | VERIFIED (`scheduler-engine/src/modules/dispatch/config-engine.client.ts:72-75`) |
| `bms-backend` | `config-api` | `CONFIG_ENGINE_BASE_URL` (`http://config-api:3101`) | `/api/config/v1/catalog/*`, `/api/config/v1/sites/:siteId/gateways/*`, `/api/config/v1/sites/:siteId/releases/*` | `Authorization: Bearer <userJwt>` + `X-API-Key: <CONFIG_ENGINE_API_KEY>` | VERIFIED (`ismartaccess_bms_backend/src/modules/engine-proxy/config-engine.client.ts`) |
| `bms-backend` | `event-api` | `EVENT_ENGINE_BASE_URL` (`http://event-api:3201`) | `/api/events/v1/sites/:siteId/devices/:id/latest`, `/history`, `/api/events/v1/sites/:siteId/feed` | `Authorization: Bearer <userJwt>` + `X-API-Key: <EVENT_ENGINE_API_KEY>` | VERIFIED (`ismartaccess_bms_backend/src/modules/engine-proxy/event-engine.client.ts`) |

---

## Startup Ordering & Priority Matrix

1. **Shared Infrastructure**: `postgres` -> `mongo` -> `redis` -> `emqx`
2. **Priority 1 — BMS Backend**: `bms-migrate` (`prisma migrate deploy` + optional RBAC/superadmin/API key provisioning) -> `bms-backend` (`/ready` = HTTP 200)
3. **Priority 2 — Config Engine**: `config-migrate` (`node config-engine/dist/infra/db/migrate.js`) -> `config-api` (`/api/config/v1/ready`) & `config-worker` (`:3102/ready`)
4. **Priority 3 — Event Engine**: `event-bootstrap` (`node device-event-engine/dist/infra/mongo/bootstrap.js`) -> `event-api` (`/api/events/v1/ready`) & `event-worker` (`:3202/ready`) & `event-batch-writer` (`:3203/ready`)
5. **Priority 4 — Scheduler Engine**: `scheduler-migrate` (`node scheduler-engine/dist/infra/db/migrate.js`) -> `scheduler-api` (`/api/scheduler/v1/ready`) & `scheduler-worker` (`:3302/ready`)
6. **Gateway**: `nginx` (dynamic DNS resolution so Priority 1 & 2 operate without Priority 3 & 4 running).
