# 07 — Environment Variables

## File Separation
- `.env` (root, gitignored): `COMPOSE_PROJECT_NAME`, `COMPOSE_FILE`, `COMPOSE_PROFILES`, `SECRETS_DIR`, `CERTS_DIR`, image tags, ingress ports.
- `${SECRETS_DIR}/infra.env`: Managed PostgreSQL, MongoDB, Redis, EMQX credentials.
- `${SECRETS_DIR}/bms-backend.env`: BMS Backend runtime secrets & upstream/downstream URLs.
- `${SECRETS_DIR}/config-engine.env`: Config Engine API/Worker/Migrate configuration.
- `${SECRETS_DIR}/event-engine.env`: Event Engine API/Worker/Batch-Writer/Bootstrap configuration.
- `${SECRETS_DIR}/scheduler-engine.env`: Scheduler Engine API/Worker/Migrate configuration.

## Cross-Service Secret Alignment
`./scripts/validate-env.sh` verifies (using SHA-256 hashes, without printing secrets):
1. `bms-backend.env` `REDIS_PASSWORD` == `infra.env` `REDIS_PASSWORD` == `event-engine.env` `REDIS_URL` password.
2. `config-engine.env` `EVENT_PROJECTION_TOKEN` == `event-engine.env` `EVENT_PROJECTION_TOKEN`.
3. `config-engine.env` `BMS_SERVICE_TOKEN` is a valid `bms_cfg_...` API key issued in `bms-backend`.
4. `event-engine.env` `BMS_SERVICE_TOKEN` is a valid `bms_evt_...` API key issued in `bms-backend`.

See [docs/audit/03-environment-variable-audit.md](audit/03-environment-variable-audit.md) for the complete per-variable inventory.
