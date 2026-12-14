# 03 — Environment Variable Audit

All environment variables below were extracted directly from Zod validation schemas and `.env.example` / `.env.release.example` files. No live `.env` secrets were read or copied.

## 1. BMS Backend (`ismartaccess_bms_backend/src/config/env.ts`)

| Variable | Req/Opt | Type / Default | Secret | Notes & Cross-Service Dependencies | Status |
|---|---|---|---|---|---|
| `PORT` | Opt | `string` (`3001`) | No | Internal HTTP + Socket.IO listen port | VERIFIED |
| `NODE_ENV` | Opt | `development\|production\|test` (`development`) | No | In `production`, sets `Secure` cookies and disables RabbitMQ consumer by default (`src/index.ts:71`, `cookie.service.ts:14`) | VERIFIED |
| `PROCESS_ROLE` | Opt | `all\|web\|worker` (`all`) | No | Read directly in `src/index.ts:25` | VERIFIED |
| `ISA_API_GATEWAY_URL` | **Req** | URL | No | Must be valid URL (e.g. `http://nginx:8080` or site URL) | VERIFIED |
| `HARDWARE_API_KEY` | **Req** | `string` (min 1) | Yes | Legacy gateway service-to-service header key | VERIFIED |
| `DATABASE_URL` | **Req** | PostgreSQL URI | Yes | Own `bms_db` database | VERIFIED |
| `MONGODB_URI` | **Req** | MongoDB URI | Yes | Read-only Mongo user; connected unconditionally in `src/index.ts:33` | VERIFIED |
| `MONGODB_EVENTS_COLLECTION` | Opt | `string` (`deviceEvents`) | No | Collection read by `DeviceEventModel` (`telemetry_events` for new Event Engine or `deviceEvents` for legacy `isa_db`) | VERIFIED |
| `REDIS_HOST`, `REDIS_PORT`, `REDIS_DB` | Opt | `localhost`, `6379`, `0` | No | Set `REDIS_HOST=redis` in Compose | VERIFIED |
| `REDIS_USERNAME`, `REDIS_PASSWORD`, `REDIS_TLS`, `REDIS_TLS_SERVER_NAME` | Opt | `""`, `""`, `false`, `""` | Yes (pass) | Match managed or external Redis auth | VERIFIED |
| `RABBITMQ_URL` | **Req** | `string` (min 1) | Yes | Zod requires non-empty string even when `RABBITMQ_CONSUMER_ENABLED=false` | VERIFIED |
| `RABBITMQ_DEVICE_QUEUE`, `RABBITMQ_CONSUMER_ENABLED` | Opt | `rule-engine.events.bms`, `undefined` | No | Defaults `false` when `NODE_ENV=production` | VERIFIED |
| `JWT_SECRET` | **Req** | `string` (min 10 in Zod; error msg says 32) | Yes | Signing secret when `JWT_ACCESS_SECRET` / `JWT_REFRESH_SECRET` unset | VERIFIED |
| `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `JWT_ACCESS_EXPIRY`, `JWT_REFRESH_EXPIRY`, `COOKIE_DOMAIN` | Opt | `900`, `604800` | Yes (secrets) | Used by `jwt.service.ts` & `cookie.service.ts` | VERIFIED |
| `SOCHIOT_EMAIL` / `USER_NAME` | **Req** | `string` | No | At least one required by `.refine()` in `env.ts:116` | VERIFIED |
| `SOCHIOT_PASSWORD` / `PASSWORD` | **Req** | `string` | Yes | At least one required by `.refine()` in `env.ts:119` | VERIFIED |
| `CONFIG_ENGINE_BASE_URL`, `CONFIG_ENGINE_API_KEY` | Opt | URL, string | Yes (key) | Set to `http://config-api:3101` + BMS `CONFIG_ENGINE` API key | VERIFIED |
| `EVENT_ENGINE_BASE_URL`, `EVENT_ENGINE_API_KEY`, `EVENT_ENGINE_DEVICE_BINDINGS` | Opt | URL, string, JSON array (`[]`) | Yes (key) | Set to `http://event-api:3201` + BMS `EVENT_ENGINE` API key | VERIFIED |
| `ENGINE_REQUEST_TIMEOUT_MS` | Opt | `number` (`10000`) | No | Upstream timeout to engines | VERIFIED |
| `CONFIG_ENGINE_COMMAND_PATH`, `CONFIG_ENGINE_DEVICE_PATH` | Opt | legacy path defaults | No | Legacy gateway paths | VERIFIED |
| `FRONTEND_URL`, `ALLOWED_ORIGINS`, `COMPANY_NAME` | Opt | `http://localhost:3000`, `""`, `BMS Platform` | No | CORS & email templates (`src/config/cors.ts:39,51`) | VERIFIED |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`, `SMTP_FROM_NAME`, `SMTP_REPLY_TO`, `SMTP_TLS` | Opt | — | Yes (`SMTP_PASS`) | Email service disables gracefully if `SMTP_USER`/`SMTP_PASS` missing | VERIFIED |
| `REPORT_OUTPUT_DIR`, `AUTO_RESYNC_WINDOW_DAYS`, `MAX_BACKFILL_DAYS`, `BACKFILL_BATCH_DAYS` | Opt | `./reports`, `15`, `365`, `1` | No | Rollup/backfill bounds | VERIFIED |
| `TZ` | Opt | — (`Asia/Kolkata` in Compose) | No | Recommended `Asia/Kolkata` or `UTC` | VERIFIED |

---

## 2. Config Engine (`Bms_config_engine/config-engine/src/config/env.ts`)

| Variable | Role | Req in Prod | Default | Secret | Notes | Status |
|---|---|---|---|---|---|---|
| `NODE_ENV`, `LOG_LEVEL` | All | Opt (`production`, `info`) | `development`, `info` | No | `NODE_ENV=production` skips local `.env` loading | VERIFIED |
| `DATABASE_URL` | All | **Req** | — | Yes | `postgresql://config_engine:<pw>@postgres:5432/config_engine` | VERIFIED |
| `API_HOST`, `API_PORT` | `api` | Opt | `127.0.0.1` (`0.0.0.0` in Docker), `3101` | No | Must be `0.0.0.0` in container | VERIFIED |
| `WORKER_HEALTH_HOST`, `WORKER_HEALTH_PORT` | `worker` | Opt | `127.0.0.1` (`0.0.0.0` in Docker), `3102` | No | Must be `0.0.0.0` in container | VERIFIED |
| `BMS_ADAPTER_MODE` | `api`, `worker` | **Req (`bms`)** | `bms` in prod | No | `dev` forbidden in `NODE_ENV=production` | VERIFIED |
| `BMS_AUTH_BASE_URL`, `BMS_LOCATION_BASE_URL`, `BMS_AUTH_ISSUER`, `BMS_AUTH_AUDIENCE`, `BMS_SERVICE_TOKEN`, `BMS_AUTH_INTROSPECT_PATH`, `BMS_ADAPTER_TIMEOUT_MS` | `api`, `worker` | **Req** (first 5 + `introspectPath`!) | `introspectPath` unset in `env.ts` -> **must be `/api/v1/internal/auth/introspect`**! | Yes (`BMS_SERVICE_TOKEN`) | `createProductionBmsAdapters` throws if `BMS_AUTH_INTROSPECT_PATH` missing (`http-adapter.ts:424`)! | VERIFIED |
| `MQTT_BROKER_URL`, `MQTT_USERNAME`, `MQTT_PASSWORD`, `MQTT_CA_CERT_PATH`, `MQTT_CLIENT_CERT_PATH`, `MQTT_CLIENT_KEY_PATH`, `MQTT_CONNECT_TIMEOUT_MS`, `MQTT_PUBLISH_TIMEOUT_MS` | `worker` (and `api` reads `MQTT_BROKER_URL` for host/port fallback) | **Req** (`mqtts://`, user, pass) | `dev-installation-01`, `bms/v1` | Yes (`MQTT_PASSWORD`) | Worker uses `mqtts://emqx:8884` | VERIFIED |
| `MQTT_INSTALLATION_ID`, `MQTT_TOPIC_PREFIX`, `MQTT_PUBLIC_HOST`, `MQTT_PORT`, `MQTT_TLS_ENABLED`, `MQTT_ALLOW_ANONYMOUS` | `api`, `worker` | Opt (`TLS=true`, `ANON=false` enforced in prod) | `dev-installation-01`, `bms/v1`, `8883` | No | `MQTT_PUBLIC_HOST` & `MQTT_PORT` are returned in provisioning packages (`app.ts:197-198`) | VERIFIED |
| `EMQX_ADMIN_URL`, `EMQX_API_KEY`, `EMQX_API_SECRET` | `api`, `worker` | **Req in prod** (`credentials/factory.ts:25`) | — | Yes (key/secret) | Must point to `http://emqx:18083` | VERIFIED |
| `CONFIG_SIGNING_SECRET`, `CREDENTIAL_EXPORT_ENCRYPTION_KEY` | `api`, `worker` | Opt in Zod (min 16), **Sec Req** | — | Yes | Must be unique >=32-char secrets | VERIFIED |
| `EVENT_ENGINE_INTERNAL_URL`, `EVENT_PROJECTION_TOKEN` | `api`, `worker` | Opt (paired) | — | Yes (token) | If `EVENT_ENGINE_INTERNAL_URL` set, `EVENT_PROJECTION_TOKEN` is required | VERIFIED |
| `GATEWAY_ONBOARDING_MODE`, `HARDWARE_AUTO_DISCOVERY_ENABLED`, `GATEWAY_BINDING_VALIDATION_ENABLED`, `CONFIG_ACK_REQUIRED`, `CONFIG_MAX_PAYLOAD_BYTES`, `TELEMETRY_REPLAY_MAX_DAYS`, `HARDWARE_MAPPING_CACHE_ENABLED`, `LEGACY_MQTT_COMPATIBILITY_ENABLED` | `api`, `worker` | Opt (`BINDING_VALIDATION=true` enforced in prod) | `PRE_PROVISIONED`, `true`, `24576`, `15` | No | Protocol & onboarding controls | VERIFIED |

---

## 3. Device Event Engine (`Bms_config_engine/device-event-engine/src/config/env.ts`)

| Variable | Role | Req in Prod | Default | Secret | Notes | Status |
|---|---|---|---|---|---|---|
| `MONGODB_URI`, `MONGO_DB`, `MONGODB_ADMIN_URI` | All (`ADMIN` for bootstrap) | **Req** | `MONGO_DB=device_events` | Yes | Scoped `event_engine` user on `device_events` | VERIFIED |
| `REDIS_URL` | `api` (opt), `worker` (if stream), `batch-writer` (**Req**) | **Req for batch-writer** | — | Yes (if Redis auth) | `redis://:pass@redis:6379` | VERIFIED |
| `EVENT_API_HOST`, `EVENT_API_PORT` | `api` | Opt | `127.0.0.1` (`0.0.0.0`), `3201` | No | API listen binding | VERIFIED |
| `EVENT_WORKER_HEALTH_HOST`, `EVENT_WORKER_HEALTH_PORT` | `worker`, `batch-writer` | Opt | `127.0.0.1` (`0.0.0.0`), `3202` | No | Worker health HTTP server | VERIFIED |
| `EVENT_PROJECTION_TOKEN` | `api` | **Req in `bms` mode** (`authorization.ts:20`) | — | Yes | Must match Config Engine `EVENT_PROJECTION_TOKEN` | VERIFIED |
| `BMS_ADAPTER_MODE`, `BMS_AUTH_BASE_URL`, `BMS_LOCATION_BASE_URL`, `BMS_AUTH_ISSUER`, `BMS_AUTH_AUDIENCE`, `BMS_SERVICE_TOKEN`, `BMS_AUTH_INTROSPECT_PATH` | `api`, `worker` | **Req in prod** (`bms`) | `/api/v1/internal/auth/introspect` | Yes (`BMS_SERVICE_TOKEN`) | `EVENT_ENGINE` API key from BMS | VERIFIED |
| `MQTT_BROKER_URL`, `EVENT_WORKER_MQTT_USERNAME`, `EVENT_WORKER_MQTT_PASSWORD`, `MQTT_CA_CERT_PATH`, `MQTT_INSTALLATION_ID`, `MQTT_TOPIC_PREFIX` | `worker` | **Req in prod** (`mqtts://`) | `dev-installation-01`, `bms/v1` | Yes (password) | Uses `svc-event-worker` | VERIFIED |
| `CONFIG_ENGINE_INTERNAL_URL`, `CONFIG_ENGINE_SERVICE_TOKEN` | `worker` | Opt (for L3 mapping lookup) | — | Yes (token) | `http://config-api:3101` + BMS key/token | VERIFIED |
| `EVENT_WORKER_ENABLE_INGESTION`, `EVENT_WORKER_ENABLE_FEED`, `EVENT_LIVE_RECEIPT_ENABLED`, `EVENT_STREAM_ENABLED` | `worker` | Opt | `true`, `false`, `false`, `false` | No | `ENABLE_FEED=true` requires Mongo replica set; `EVENT_STREAM_ENABLED=true` requires `batch-writer` + Redis | VERIFIED |
| `EVENT_BATCH_WRITER_ID`, `EVENT_BATCH_SIZE`, `EVENT_BATCH_BLOCK_MS`, `EVENT_BATCH_HEALTH_PORT` | `batch-writer` | Opt | `writer-1`, `1000`, `1000`, `3203` | No | Streams consumer config | VERIFIED |
| `TELEMETRY_REPLAY_MAX_DAYS`, `HARDWARE_MAPPING_CACHE_ENABLED`, `LEGACY_MQTT_COMPATIBILITY_ENABLED` | `worker` | Opt | `15`, `true`, `true` | No | Replay & cache controls | VERIFIED |

---

## 4. Scheduler Engine (`Bms_config_engine/scheduler-engine/src/config/env.ts`)

| Variable | Role | Req in Prod | Default | Secret | Notes | Status |
|---|---|---|---|---|---|---|
| `SCHEDULER_DATABASE_URL` | All | **Req** | — | Yes | Isolated `scheduler_engine` DB & non-superuser role | VERIFIED |
| `SCHEDULER_API_HOST`, `SCHEDULER_API_PORT` | `api` | Opt | `127.0.0.1` (`0.0.0.0`), `3301` | No | API listen binding | VERIFIED |
| `SCHEDULER_WORKER_HEALTH_HOST`, `SCHEDULER_WORKER_HEALTH_PORT` | `worker` | Opt | `127.0.0.1` (`0.0.0.0`), `3302` | No | Worker health probe | VERIFIED |
| `SCHEDULER_ENQUEUE_ENABLED` | `worker` | Opt | `false` | No | Controls occurrence enqueueing | VERIFIED |
| `CONFIG_ENGINE_BASE_URL`, `CONFIG_ENGINE_SERVICE_TOKEN` | `api`, `worker` | **Req in prod** | `http://127.0.0.1:3101` | Yes (token) | Must point to `http://config-api:3101` in Docker | VERIFIED |
| `BMS_ADAPTER_MODE`, `BMS_AUTH_BASE_URL`, `BMS_LOCATION_BASE_URL`, `BMS_AUTH_ISSUER`, `BMS_AUTH_AUDIENCE`, `BMS_SERVICE_TOKEN`, `BMS_AUTH_INTROSPECT_PATH`, `BMS_ADAPTER_TIMEOUT_MS` | `api`, `worker` | **Req in prod** (`bms`) | `/api/v1/internal/auth/introspect`, `2000` | Yes (`BMS_SERVICE_TOKEN`) | Auth & location validation | VERIFIED |
