# 09 — Database Management

## Database Ownership

```mermaid
erDiagram
    POSTGRES_16 ||--o{ bms_db : "owner: bms_user"
    POSTGRES_16 ||--o{ config_engine : "owner: config_engine"
    POSTGRES_16 ||--o{ scheduler_engine : "owner: scheduler_engine (NOSUPERUSER)"
    MONGODB_8 ||--o{ device_events : "rw: event_engine | ro: bms_readonly"
    REDIS_7 ||--o{ bms_cache_and_streams : "bms:* + Socket.IO + Event Streams"
```

## Operating Modes
- **Managed (`INFRA_MODE=managed`)**: `docker-compose.infra.yml` runs `postgres:16.8-alpine`, `mongo:8.0.6`, `redis:7.4.2-alpine`, `emqx/emqx:5.8.6` with persistent named volumes scoped by `${COMPOSE_PROJECT_NAME}`.
- **External (`INFRA_MODE=external`)**: Omit `docker-compose.infra.yml` via `./scripts/setup.sh <env> --infra external`; configure external connection URIs in `${SECRETS_DIR}/*.env`. Ensure equivalent least-privilege roles exist on the external DB servers.
