# 16 — Disaster Recovery

## Full Host Recovery Procedure
1. Provision a clean Ubuntu host with Docker & Docker Compose (`docs/02-prerequisites.md`).
2. Clone `sochiot-bms-infrastructure` and restore `${SECRETS_DIR}` (`.env`, `*.env`, `emqx/`, `certs/`) from your encrypted secrets vault (never from Git).
3. Initialize environment directories without overwriting restored secrets:
   ```bash
   ./scripts/setup.sh production --secrets-dir /opt/sochiot/secrets/production
   ```
4. Start managed stateful infrastructure only:
   ```bash
   docker compose up -d --wait postgres mongo redis emqx
   ```
5. Restore verified backup (`./scripts/restore.sh --backup-dir <path> --target all --confirm-production`), then restore EMQX `/opt/emqx/data` if gateway broker accounts were created since bootstrap.
6. Run `./scripts/deploy.sh all` and `./scripts/health-check.sh`.
7. Verify gateway MQTTS reconnection on `:8883`.
