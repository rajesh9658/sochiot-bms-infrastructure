# Monitoring and Operational Visibility

## Current Capabilities (Zero Extra Infrastructure Bloat)
None of the inspected application services (`ismartaccess_bms_backend`, `config-engine`, `device-event-engine`, `scheduler-engine`) expose a Prometheus `/metrics` endpoint in the current codebase (`VERIFIED`).

Therefore, operational monitoring relies first on native health/readiness endpoints, container resource telemetry, log rotation, and backup checks:
- **Health & Readiness + Image Digests**: `./scripts/health-check.sh`
- **Disk, Container CPU/Memory & Backup Status**: `./scripts/ops-report.sh`
- **Structured Container Logs**: `./scripts/logs.sh <service> 200 -f` (all services use `json-file` log driver with `max-size` and `max-file` rotation).

## Future Prometheus / Grafana Integration (Deferred)
Prometheus and Grafana are intentionally **not** provisioned until the application services expose `/metrics` endpoints. When `/metrics` endpoints are added, a separate `docker-compose.monitoring.yml` profile (`monitoring`) can be added on `sochiot_internal` without altering application containers.
