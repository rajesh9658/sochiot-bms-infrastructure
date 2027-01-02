# 05 — Production Deployment

1. Prepare host directories (`/opt/sochiot`):
   ```bash
   sudo mkdir -p /opt/sochiot/{deployment,secrets/production,backups,data,logs}
   sudo chown -R "$USER":"$USER" /opt/sochiot
   chmod 700 /opt/sochiot/secrets/production
   ```
2. **Stage 1 — Generate & Edit Envs** (pass `--skip-certs` so you can finalize domain/ports before generating TLS certificates):
   ```bash
   cd /opt/sochiot/deployment/sochiot-bms-infrastructure
   ./scripts/setup.sh production \
     --secrets-dir /opt/sochiot/secrets/production \
     --host bms.example.com \
     --profiles bms-backend,config-engine,event-engine,scheduler-engine,frontend,gateway \
     --skip-certs
   ```
   Edit `.env` (domain, loopback ports if behind host Nginx), `/opt/sochiot/secrets/production/seed.env` (`SUPERADMIN_EMAIL`, `SUPERADMIN_PASSWORD`, `SEED_*`), `bms-backend.env` (`FRONTEND_URL`, `ALLOWED_ORIGINS`, `COOKIE_DOMAIN`, optional `SMTP_*`), and `config-engine.env` (`MQTT_PUBLIC_HOST`, `MQTT_PORT`).
3. **Stage 2 — Generate Certificates**:
   ```bash
   ./scripts/gen-certs.sh
   ```
   Or install CA-signed TLS certificates into `/opt/sochiot/secrets/production/certs/` (`ca.pem`, `server-cert.pem`, `server-key.pem`) for direct HTTPS (`:443`) / MQTTS (`:8883`) — use `./scripts/gen-certs.sh --force` if rotating internal certs after editing domains.
4. **Stage 3 — Migrate, Seed Service API Keys & Test Readiness**:
   ```bash
   ./scripts/seed-bms.sh --with-migrations
   ./scripts/preflight.sh
   ./scripts/deploy.sh all
   ./scripts/health-check.sh
   ```
   Confirm every service shows `HEALTHY` / `READY` before exposing traffic publicly. With `frontend` and `gateway` enabled, container Nginx serves the BMS web UI (`raj967/sochiot-frontend:latest`) on `/` alongside `/api/*` and `/socket.io/`.

## Stage 4 — Go Live & Baseline Backup

Enable/reload your host Nginx proxy (if using `--host-nginx` or loopback container Nginx ports) and firewall rules (`80/tcp`, `443/tcp`, `8883/tcp`), verify public routes + `/ready`, and take an immediate baseline backup:
   ```bash
   BACKUP_ROOT=/opt/sochiot/backups ./scripts/backup.sh
   ```
