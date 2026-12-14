# 18 — Offline / Air-Gapped Deployment

## Export on Connected Build/Bastion Host
```bash
docker login
./scripts/offline-export.sh ./sochiot-bms-images.tar.gz
```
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
