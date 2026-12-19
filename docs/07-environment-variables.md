# 07 — Environment configuration

## First installation

1. Run setup for the selected [deployment environment](03-first-installation.md). To generate files separately from host prerequisite checks, use `./scripts/copy-envs.sh staging --profiles full`. The `--raw` option copies templates with unresolved placeholders.
2. Open the root `.env`. Verify the environment, infrastructure mode, profiles, image tags, bind addresses and ports. Locate the active directory using `SECRETS_DIR`. For staging this usually points to `environments/staging/.secrets/`.
3. In `seed.env`, set the [initial administrator and organization](21-fresh-migration-and-seeding.md). Keep `SEED_ISSUE_SERVICE_KEYS=true` for automatic key generation.
4. In `bms-backend.env`, configure `FRONTEND_URL` and any additional comma-separated `ALLOWED_ORIGINS`. Configure `SMTP_*` for email and `ALERT_WEBHOOK_URL` for telemetry rollup alerts if needed.
5. In `config-engine.env`, check the device-facing `MQTT_PUBLIC_HOST` and `MQTT_PORT`. Managed workers use `MQTT_BROKER_URL=mqtts://emqx:8884` internally. Set both `MQTT_CLIENT_CERT_PATH` and `MQTT_CLIENT_KEY_PATH` to mounted container paths only when the broker requires mutual TLS.
6. Match the Event Engine installation ID and MQTT topic prefix to Config Engine. Check the shared values listed below. Managed database credentials come from `infra.env` and broker credentials from `emqx/bootstrap-*`.
7. Run `./scripts/seed-bms.sh --with-migrations` on a fresh database, then `./scripts/preflight.sh`. Continue with deployment in the selected environment guide.

## Legacy Sochiot login

1. Set `ISA_API_GATEWAY_URL` in `bms-backend.env` to the gateway serving `/api/auth-engine/login`. The bundled Nginx configuration lacks this route.
2. Replace the example `SOCHIOT_EMAIL` and generated `SOCHIOT_PASSWORD` with credentials issued by that gateway. To use `USER_NAME` and `PASSWORD`, clear the corresponding primary values first. The backend requires one nonempty value from each pair.
3. Verify legacy login separately after deployment. Preflight checks credential presence. The local BMS superadmin in `seed.env` belongs to a separate login system.

## Cross-service secret alignment
- The BMS `REDIS_PASSWORD` and the password in the Event Engine `REDIS_URL` come from `infra.env` in managed mode. `./scripts/validate-env.sh` checks the BMS password against `infra.env`.
- Config Engine's `EVENT_ENGINE_INTERNAL_URL` requires `EVENT_PROJECTION_TOKEN`. The validator checks that the token matches the Event Engine token when both services are enabled.
- `./scripts/seed-bms.sh` writes the issued Config Engine key into Config Engine's `BMS_SERVICE_TOKEN`, the backend's `CONFIG_ENGINE_API_KEY`, and the scheduler's `CONFIG_ENGINE_SERVICE_TOKEN`. It writes the issued Event Engine key into Event Engine's `BMS_SERVICE_TOKEN` and `CONFIG_ENGINE_SERVICE_TOKEN`, and the backend's `EVENT_ENGINE_API_KEY`. Scheduler Engine uses its own issued key for `BMS_SERVICE_TOKEN`.


See [docs/audit/03-environment-variable-audit.md](audit/03-environment-variable-audit.md) for the complete per-variable inventory.

## Existing installations

1. Read `SECRETS_DIR` from the root `.env`. Edit files in that directory. Setup preserves existing files, so compare their variable names with the corresponding templates in `services/` and `infrastructure/`.
2. Add missing settings while preserving issued keys and deployment-specific values. The optional backend aliases, webhook URL and MQTT client certificate paths can stay blank.
3. Run `./scripts/validate-env.sh` and `docker compose config --quiet`. Correct any errors before recreating services.
4. Recreate affected containers so they load the edited files. For example, after backend and Config Engine changes, run `docker compose up -d --no-deps --force-recreate bms-backend config-api config-worker` on a running stack.
5. Run `docker compose ps -a` and `./scripts/health-check.sh`. Check each affected service.
