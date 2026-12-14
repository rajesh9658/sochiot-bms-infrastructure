# 20 — Acceptance Testing & Real-Device Integration Checklist

## Part 1: Infrastructure Acceptance Checks
1. `./scripts/setup.sh staging` completes without errors.
2. `./scripts/preflight.sh` passes (`validate-env.sh` + `docker compose config --quiet`).
3. `./scripts/deploy.sh bms-backend` brings up `postgres`, `mongo`, `redis`, `emqx`, `bms-migrate`, `bms-backend`, and `nginx`; `/ready` returns HTTP 200.
4. `./scripts/deploy.sh config-engine` runs `config-migrate` and brings up `config-api` (`/api/config/v1/ready` = 200) and `config-worker` (`:3102/ready` = 200).
5. `docker compose up -d --build bms-backend` recreates only `bms-backend` without restarting `config-api` or `postgres`.
6. Public Nginx blocks `/api/v1/internal/auth/introspect` and `/internal/config/v1/` with `404`.
7. `./scripts/backup.sh` produces SHA-256 verified backups.

## Part 2: Real-Device Integration Test Checklist (Requires Physical/Test Gateway)
> Note: Hardware verification must NOT be marked complete without an actual connected device or validated gateway test run.

- [ ] **Device Enrollment**: Hardware registered in `config-engine` (`PRE_PROVISIONED` or `CLAIM_BASED`) and linked to BMS site.
- [ ] **Device Authentication**: Gateway connects to EMQX `:8883` (`MQTTS`) using `ca.pem` and provisioned credentials (`CONNACK 0`).
- [ ] **MQTT ACL Isolation**: Gateway can publish/subscribe only on its own `bms/{installationId}/v1/gateways/{hardwareId}/*` topics; cross-gateway publish is denied.
- [ ] **Configuration Delivery**: Config release published in `config-api` is delivered via `config-worker` to `.../config/offer`.
- [ ] **Device Acknowledgment**: Gateway publishes apply report (`.../config/report`); `config_apply_reports` & `gateway_config_states` reflect `applied`.
- [ ] **Telemetry Publishing**: Gateway publishes live telemetry (`.../telemetry/live`) with `module_id`.
- [ ] **Event Ingestion**: `event-worker` + `event-batch-writer` persist events into MongoDB `device_events.telemetry_events` (`event-engine` profile).
- [ ] **Site & Device Association**: `bms-backend` and `event-api` return telemetry scoped to authorized tenant and `siteId`.
- [ ] **Database Persistence**: Data survives `docker compose restart` and container recreation (`docker compose up -d --build`).
- [ ] **Offline Recovery**: Buffered SD-card replay messages (`.../telemetry/replay`) reconcile cleanly after LAN/broker disconnect.
