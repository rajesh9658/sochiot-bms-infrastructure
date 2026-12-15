# 18 — Offline / Air-Gapped Deployment

## Export on Connected Build/Bastion Host
```bash
docker login
./scripts/offline-export.sh ./sochiot-bms-images.tar.gz
```
Exports `raj967/sochiot-bms-backend:latest`, `raj967/sochiot-config-engine:latest`, `raj967/sochiot-device-event-engine:latest`, `raj967/sochiot-scheduler-engine:latest`, `nginx:1.27.4-alpine`, `postgres:16.8-alpine`, `mongo:8.0.6`, `redis:7.4.2-alpine`, `emqx/emqx:5.8.6`, and `docker.swagger.io/swaggerapi/swagger-ui:latest`.
Transfer `sochiot-bms-infrastructure` (repo), `sochiot-bms-images.tar.gz`, and `sochiot-bms-images.tar.gz.sha256` to the air-gapped server.

## Import & Deploy on Air-Gapped Host
```bash
./scripts/offline-import.sh ./sochiot-bms-images.tar.gz
./scripts/setup.sh onprem --offline
./scripts/preflight.sh
./scripts/deploy.sh all
```
With `docker-compose.offline.yml` active in `COMPOSE_FILE` (`APP_PULL_POLICY=never`), `docker compose up -d --build` runs strictly from local loaded images without contacting Docker Hub.

## Offline Runtime Notes
- All core HTTP, MQTT, PostgreSQL, MongoDB, and Redis operations work completely offline on LAN (`VERIFIED`).
- External SMTP (`SMTP_HOST`) is optional; if unreachable/unconfigured, `EmailService` logs a warning and continues (`VERIFIED`).
