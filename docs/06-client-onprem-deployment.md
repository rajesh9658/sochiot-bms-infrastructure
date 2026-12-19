# 06 — On-premises deployment

1. Choose one setup command for a fresh checkout. Replace `bms.corp.local` with the customer LAN hostname.
   - Managed databases and broker — `./scripts/setup.sh onprem --host bms.corp.local`
   - Existing databases and broker — `./scripts/setup.sh onprem --host bms.corp.local --infra external`
2. Check `NGINX_SERVER_NAME` in the root `.env` and `MQTT_PUBLIC_HOST` in `environments/onprem/.secrets/config-engine.env`. Distribute the internal CA certificate to clients and gateways that need it.
3. Follow the [environment checklist](07-environment-variables.md). For external infrastructure, configure the PostgreSQL, MongoDB, Redis, MQTT and EMQX management endpoints and credentials in the relevant service files before migration.
4. For an isolated LAN, follow the [offline deployment guide](18-offline-deployment.md) to prepare local images.
5. Configure `seed.env`. For a fresh database, run `./scripts/seed-bms.sh --with-migrations`.

## Validate, deploy and verify

Run each command after the previous one succeeds.

```bash
./scripts/preflight.sh
./scripts/deploy.sh all
docker compose ps -a
./scripts/health-check.sh
```

Compare the running services with the selected profiles. Check for successful migration jobs and `READY` or `HEALTHY` results.
