# 04 — Network and Port Audit

## Container Ports & Exposure Matrix

| Service | Internal Listen | Health / Readiness Endpoint | External Exposure Rule | Docker DNS Name | Status |
|---|---|---|---|---|---|
| `nginx` (Gateway) | `0.0.0.0:8080` (HTTP) / `8443` (HTTPS in container, mapped to host `80`/`443` or `${NGINX_HTTP_PORT}`) | `GET /nginx-health` (proposed) | **Public ingress** (only HTTP/HTTPS ingress) | `nginx` | VERIFIED / PROPOSED |
| `bms-backend` | `0.0.0.0:3001` | `GET /health`, `GET /ready`, `GET /api/v1/health`, `GET /api/v1/ready` | Private on internal network (or `127.0.0.1:3001` if host Nginx used) | `bms-backend` | VERIFIED |
| `config-api` | `0.0.0.0:3101` | `GET /health`, `GET /ready`, `GET /api/config/v1/health`, `GET /api/config/v1/ready` | Private; routed via Nginx `/api/config/v1/` | `config-api` | VERIFIED |
| `config-worker` | `0.0.0.0:3102` | `GET /health`, `GET /ready` | Private only | `config-worker` | VERIFIED |
| `event-api` | `0.0.0.0:3201` | `GET /health`, `GET /ready`, `GET /api/events/v1/health`, `GET /api/events/v1/ready` | Private; routed via Nginx `/api/events/v1/` | `event-api` | VERIFIED |
| `event-worker` | `0.0.0.0:3202` | `GET /health`, `GET /ready` | Private only | `event-worker` | VERIFIED |
| `event-batch-writer` | `0.0.0.0:3203` | `GET /health`, `GET /ready` | Private only | `event-batch-writer` | VERIFIED |
| `scheduler-api` | `0.0.0.0:3301` | `GET /health`, `GET /ready`, `GET /api/scheduler/v1/health`, `GET /api/scheduler/v1/ready` | Private; routed via Nginx `/api/scheduler/v1/` | `scheduler-api` | VERIFIED |
| `scheduler-worker` | `0.0.0.0:3302` | `GET /health`, `GET /ready` | Private only | `scheduler-worker` | VERIFIED |
| `emqx` | `1883` (TCP), `8883` (MQTTS device), `8884` (MQTTS internal), `18083` (Dashboard/API) | `emqx ctl status` | **Public/LAN**: `8883` (MQTTS; optional `1883` in on-prem/staging if TLS disabled). **Private**: `8884`, `18083` (`127.0.0.1` loopback at most) | `emqx` | VERIFIED |
| `postgres` | `5432` | `pg_isready` | **Private only** (never exposed publicly) | `postgres` | VERIFIED |
| `mongo` | `27017` | `mongosh ... ping` | **Private only** (never exposed publicly) | `mongo` | VERIFIED |
| `redis` | `6379` | `redis-cli ping` | **Private only** (never exposed publicly) | `redis` | VERIFIED |

---

## Verified Gateway Route Prefixes (`nginx`)

Derived from `ismartaccess_bms_backend/src/app.ts`, `Bms_config_engine/infra/nginx/release.conf`, and service `app.ts` files:

- `/api/v1/` -> `http://bms-backend:3001` (exact prefix preserved, no trailing slash rewrite) [VERIFIED]
- `/socket.io/` -> `http://bms-backend:3001` (WebSocket `Upgrade` + `Connection` headers required) [VERIFIED]
- `/invitations/` -> `http://bms-backend:3001` (public invitation links mounted at `/invitations` in `ismartaccess_bms_backend/src/app.ts:96`) [VERIFIED]
- `/api/config/v1/` -> `http://config-api:3101` (plus `/api/config/v1/openapi.json` -> `/openapi.json`) [VERIFIED]
- `/api/events/v1/` -> `http://event-api:3201` (plus `/api/events/v1/openapi.json` -> `/openapi.json`) [VERIFIED]
- `/api/scheduler/v1/` -> `http://scheduler-api:3301` (plus `/api/scheduler/v1/openapi.json` -> `/openapi.json`) [VERIFIED]
- `/swagger/` -> `http://swagger-ui:8080` (optional `swagger` profile, fetching live specs via `/swagger/specs/{config,events,scheduler}.json`) [PROPOSED]
- **Explicitly Blocked (`404` / `403`) on public Nginx**:
  - `/api/v1/internal/` (BMS service introspection endpoint) [VERIFIED]
  - `/internal/` (Config Engine `/internal/config/v1/*` and Event Engine `/internal/events/v1/*`) [VERIFIED]
  - `/bootstrap/v1/` (Legacy claim-based device bootstrap; blocked unless explicitly needed) [PROPOSED]

---

## Network Segmentation Design

1. `sochiot_edge` (bridge): `nginx`, `bms-backend`, `config-api`, `event-api`, `scheduler-api`, `emqx`.
2. `sochiot_internal` (`internal: true` bridge): `postgres`, `mongo`, `redis`, `emqx`, plus all backend APIs and workers. Prevents direct internet egress or external ingress to databases/caches while allowing `emqx` to sit on `edge` for `:8883` device MQTTS traffic.
3. **Note on `config-worker` / `event-worker` / `scheduler-worker` internet access**: None required at runtime unless `bms-backend` uses external SMTP (`SMTP_HOST`). Keeping `bms-backend` able to reach external SMTP via default/egress network (when configured) while `postgres`/`mongo`/`redis` remain on `internal: true` provides clean isolation.
