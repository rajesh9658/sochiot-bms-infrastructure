# 17 — Security

- **Zero Secrets in Git**: All `.env`, `*.env`, `environments/**/.secrets/`, `*.pem`, `*.key`, and `backups/` are excluded via `.gitignore`.
- **Read-Only Docker Hub Tokens**: Use a read-only PAT on deployment servers (`docker login`).
- **Network Isolation**: `postgres`, `mongo`, `redis`, `config-worker`, `event-worker`, `event-batch-writer`, and `scheduler-worker` reside exclusively on `sochiot_internal` (`internal: true`).
- **Least-Privilege Database Roles**:
  - `bms_user` owns `bms_db`; `config_engine` owns `config_engine`; `scheduler_engine` owns `scheduler_engine` (`NOSUPERUSER NOCREATEDB NOCREATEROLE`); `PUBLIC` access revoked.
  - `event_engine` holds `readWrite` strictly on MongoDB `device_events`; `bms_readonly` holds `read` strictly on `device_events`.
- **Gateway Edge Filtering**: Nginx blocks `/api/v1/internal/`, `/internal/`, and `/bootstrap/v1/` externally.
- **Image Inspection Caveat**: Any authorized deployment host that pulls Docker Hub images can inspect compiled JS inside image layers; never embed runtime secrets or private keys in `Dockerfile` or build args.
