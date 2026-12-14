# 08 — Existing Architecture Summary

## End-to-End Platform Architecture (Verified from Code)

1. **Edge / Gateway Plane (`EMQX 5.8.6`)**:
   - Physical ESP32/BMS gateways connect over **MQTTS (`:8883`)** using `PRE_PROVISIONED` (or `HYBRID`/`CLAIM_BASED`) per-hardware credentials stored in EMQX `built_in_database` (`use_username_as_clientid = true` in `zone = device`).
   - Strict ACLs (`config-engine/src/infra/credentials/emqx-broker-admin.ts` + `acl.conf`) scope each gateway to `bms/{installationId}/v1/gateways/{hardwareId}/*` and legacy `bms/v1/{hardwareId}/*` topics.
   - Internal workers (`config-worker`, `event-worker`) connect over private **MQTTS (`:8884`)** where `use_username_as_clientid` is disabled, allowing unique per-process client IDs and shared subscriptions (`$share/cfg-workers/...`, `$share/evt-workers/...`).

2. **Core Authority Plane (`bms-backend`)**:
   - Owns users, RBAC roles/permissions, companies, tenants, zones, tenant areas, sites, buildings, areas, assets, BMS devices, telemetry snapshots, reports, tickets, and service API keys (`bms_db` PostgreSQL).
   - Issues JWT access/refresh tokens (`iss=bms-platform`, `aud=bms-api`, `HS256`) and validates revocation in Redis (`bms:blacklist:*`).
   - Exposes `POST /api/v1/internal/auth/introspect` (`X-API-Key` protected, private to internal network) and `GET /api/v1/sites/:siteId`, `GET /api/v1/sites/:siteId/assets` for Config Engine and Event Engine.
   - Proxies `/api/v1/config-engine/*` and `/api/v1/event-engine/*` to downstream engines when invoked via BMS API.
   - Serves Socket.IO real-time updates (`/socket.io/`) backed by Redis pub/sub adapter.

3. **Device Configuration Plane (`config-engine`)**:
   - `config-api` (`:3101`) manages hardware registry, gateway onboarding/linking, RS485 buses, Modbus devices, tags, templates, compiled immutable releases, and commands (`config_engine` PostgreSQL schema).
   - `config-api` and `config-worker` (`:3102`) call EMQX HTTP API (`:18083`) to provision/rotate/suspend/revoke gateway credentials and ACL rules, and publish config/command payloads over MQTT (`:8884`).
   - Dispatches projection updates (`gateway.registry_changed`, `config.release_published`, `config.release_application_verified`) and cache invalidations to `event-api` (`http://event-api:3201/internal/events/v1/*`) using `EVENT_PROJECTION_TOKEN`.

4. **Telemetry Ingestion & Query Plane (`device-event-engine`)**:
   - `event-worker` (`:3202`) subscribes to MQTT telemetry (`:8884`), resolves L1/L2/L3 `hardwareId + binding + moduleId` mappings via MongoDB projections and `config-api` (`http://config-api:3101/internal/config/v1/hardware/:id/mapping`), and either writes directly to MongoDB `device_events` or enqueues onto Redis Streams (`EVENT_STREAM_ENABLED=true`).
   - `event-batch-writer` (`:3203`) consumes Redis Streams and batch-writes into MongoDB `device_events.telemetry_events`.
   - `event-api` (`:3201`) serves authenticated `/api/events/v1/*` telemetry queries and `/internal/events/v1/*` projection/invalidation endpoints.

5. **Automation & Rollout Plane (`scheduler-engine`)**:
   - `scheduler-api` (`:3301`) and `scheduler-worker` (`:3302`) manage time-based schedule definitions and occurrences (`scheduler_engine` PostgreSQL schema) and dispatch rollouts/commands to `config-api` (`http://config-api:3101/internal/config/v1/scheduled-*`).
