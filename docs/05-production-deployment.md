# 05 — Production Deployment

1. Prepare host directories (`/opt/sochiot`):
   ```bash
   sudo mkdir -p /opt/sochiot/{deployment,secrets/production,backups,data,logs}
   sudo chown -R "$USER":"$USER" /opt/sochiot
   chmod 700 /opt/sochiot/secrets/production
   ```
2. Clone into `/opt/sochiot/deployment/sochiot-bms-infrastructure`:
   ```bash
   cd /opt/sochiot/deployment/sochiot-bms-infrastructure
   ./scripts/setup.sh production --secrets-dir /opt/sochiot/secrets/production
   ```
3. Install CA-signed TLS certificates into `/opt/sochiot/secrets/production/certs/` (`ca.pem`, `server-cert.pem`, `server-key.pem`) for Nginx HTTPS (`:443`) and EMQX MQTTS (`:8883`).
4. Set production domain & broker host in `.env` (`NGINX_SERVER_NAME`), `bms-backend.env` (`FRONTEND_URL`, `COOKIE_DOMAIN`), and `config-engine.env` (`MQTT_PUBLIC_HOST`).
5. Validate & deploy:
   ```bash
   ./scripts/preflight.sh
   ./scripts/deploy.sh bms-backend
   ./scripts/deploy.sh config-engine
   ./scripts/health-check.sh
   ```
6. Take an immediate post-install baseline backup:
   ```bash
   BACKUP_ROOT=/opt/sochiot/backups ./scripts/backup.sh
   ```
