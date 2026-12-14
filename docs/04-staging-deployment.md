# 04 — Staging Deployment

1. Initialize staging (`COMPOSE_PROJECT_NAME=sochiot-staging`, ports `8080`/`8443`, Swagger UI at `http://<host>:8080/swagger/`, loopback EMQX `1884` & dashboard `18083`):
   ```bash
   ./scripts/setup.sh staging
   ```
2. Configure `environments/staging/.secrets/config-engine.env` (`MQTT_PUBLIC_HOST`, `BMS_SERVICE_TOKEN`).
3. Validate and deploy:
   ```bash
   ./scripts/preflight.sh
   ./scripts/deploy.sh all
   ```
4. Routine staging updates:
   ```bash
   docker compose up -d --build
   ```
5. Staging uses isolated `sochiot-staging_*` volumes and `sochiot-staging_internal` / `sochiot-staging_edge` networks, preventing collisions with production on shared hosts.
