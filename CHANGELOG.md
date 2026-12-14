# Changelog

## [1.0.0] - 2026-12-14
### Added
- Completed codebase-derived audit (`docs/audit/01`–`08`) for `ismartaccess_bms_backend` and `Bms_config_engine`.
- Added image-only modular Compose stack (`docker-compose.yml`, `docker-compose.infra.yml`, `docker-compose.staging.yml`, `docker-compose.production.yml`, `docker-compose.onprem.yml`, `docker-compose.offline.yml`, `docker-compose.host-nginx.yml`).
- Added sanitized service environment templates (`services/*/.env.example`), infra templates (`infrastructure/infra.env.example`), and environment overlays (`environments/*/.env.example`).
- Added PostgreSQL least-privilege role initialization, MongoDB scoped user initialization, Redis persistence config, and EMQX 5.8.6 TLS/ACL configuration.
- Added Nginx reverse proxy template with dynamic Docker DNS resolution and internal route blocking.
- Added Ubuntu Bash lifecycle scripts (`setup.sh`, `init-env.sh`, `validate-env.sh`, `preflight.sh`, `deploy.sh`, `update.sh`, `rollback.sh`, `health-check.sh`, `logs.sh`, `backup.sh`, `restore.sh`, `offline-export.sh`, `offline-import.sh`, `ops-report.sh`).
- Added full operational documentation (`docs/01`–`20`) with Mermaid architecture and flow diagrams.
