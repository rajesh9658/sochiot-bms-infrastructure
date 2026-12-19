# 04 — Staging deployment

1. Run `./scripts/setup.sh staging --profiles full` from a fresh checkout.
2. Verify the root `.env` selects `sochiot-staging`. The default host ports are HTTP 8080, HTTPS 8443 and MQTTS 8883.
3. Follow the [environment checklist](07-environment-variables.md) under `environments/staging/.secrets/`. Confirm devices can reach `MQTT_PUBLIC_HOST`.
4. For a fresh database, run `./scripts/seed-bms.sh --with-migrations` to create the initial account and issue service keys.

## Validate, deploy and verify

Run each command after the previous one succeeds.

```bash
./scripts/preflight.sh
./scripts/deploy.sh all
docker compose ps -a
./scripts/health-check.sh
```

Compare the running services with the selected profiles. Check for successful migration jobs and `READY` or `HEALTHY` results.

Check `http://<host>:8080/swagger/` for the API documentation. For later changes, follow [existing installations](07-environment-variables.md#existing-installations).
