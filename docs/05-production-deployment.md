# 05 — Production Deployment

1. Prepare host directories (`/opt/sochiot`):
   ```bash
   sudo mkdir -p /opt/sochiot/{deployment,secrets/production,backups,data,logs}
   sudo chown -R "$USER":"$USER" /opt/sochiot
   chmod 700 /opt/sochiot/secrets/production
   ```
2. From a checkout cloned into `/opt/sochiot/deployment/sochiot-bms-infrastructure`, initialize production (pass `--host` with your public domain and include `event-engine,scheduler-engine` if using those engines; omit `swagger` unless explicitly needed):
   ```bash
   cd /opt/sochiot/deployment/sochiot-bms-infrastructure
   ./scripts/setup.sh production \
     --secrets-dir /opt/sochiot/secrets/production \
     --host bms.example.com \
     --profiles bms-backend,config-engine,event-engine,scheduler-engine,frontend,gateway
   ```
3. Install CA-signed TLS certificates into `/opt/sochiot/secrets/production/certs/` (`ca.pem`, `server-cert.pem`, `server-key.pem`) for Nginx HTTPS (`:443`) and EMQX MQTTS (`:8883`), unless TLS is terminated by host Nginx.
4. Set production domain & broker host in `.env` (`NGINX_SERVER_NAME`), `bms-backend.env` (`FRONTEND_URL`, `ALLOWED_ORIGINS`, `COOKIE_DOMAIN`), and `config-engine.env` (`MQTT_PUBLIC_HOST`). With `frontend` and `gateway` enabled, `https://<NGINX_SERVER_NAME>/` serves the BMS web UI (`raj967/sochiot-frontend:latest`) on the same origin as `/api/*` and `/socket.io/`.
5. Review the [environment checklist](07-environment-variables.md) and configure `/opt/sochiot/secrets/production/seed.env`. For a fresh database, run `./scripts/seed-bms.sh --with-migrations`.

## Validate, deploy and verify

Run each command after the previous one succeeds.

```bash
./scripts/preflight.sh
./scripts/deploy.sh all
docker compose ps -a
./scripts/health-check.sh
```

Compare the running services with the selected profiles. Check for successful migration jobs and `READY` or `HEALTHY` results.

## Baseline backup

Take an immediate post-install baseline backup:
   ```bash
   BACKUP_ROOT=/opt/sochiot/backups ./scripts/backup.sh
   ```
