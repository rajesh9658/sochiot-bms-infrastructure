# 06 — Client On-Premises / Intranet Deployment

## Overview
Supports isolated customer LAN/intranet installations with local PostgreSQL, MongoDB, Redis, EMQX, and Nginx — zero runtime internet dependency.

## Setup
```bash
./scripts/setup.sh onprem
```

## Customer LAN Configuration
1. **LAN Binding / DNS**:
   - Set `NGINX_SERVER_NAME` in `.env` (e.g., `bms.corp.local` or LAN IP).
   - Set `MQTT_PUBLIC_HOST` in `environments/onprem/.secrets/config-engine.env` to the reachable LAN IP or internal DNS name of the EMQX host.
   - If the customer uses self-signed/internal CA certificates, distribute `environments/onprem/.secrets/certs/ca.pem` in gateway provisioning packages and mobile/client trust stores.
2. **External Infrastructure Reuse**:
   ```bash
   ./scripts/setup.sh onprem --infra external
   ```
   Update `DATABASE_URL`, `MONGODB_URI`, `REDIS_HOST`, `MQTT_BROKER_URL`, and `EMQX_ADMIN_URL` in `$SECRETS_DIR/*.env` to point to the customer's existing databases/broker.
3. **External Dependencies Note**:
   - Core BMS, Config Engine, Event Engine, Scheduler Engine, and EMQX operate 100% offline on LAN (`VERIFIED`).
   - Optional SMTP email alerts (`SMTP_HOST`) require reachable LAN or internet SMTP relay; if unconfigured, `EmailService` logs a warning and skips sending without failing startup (`VERIFIED` in `ismartaccess_bms_backend/src/modules/notifications/infrastructure/email.service.ts:40-43`).
