# 11 — Nginx and API Routing

```mermaid
flowchart LR
    Client["Client"] --> Nginx["Nginx (:8080/:8443 or :80/:443)"]
    Nginx -->|"/"| FE["frontend:80 (frontend profile)"]
    Nginx -->|"/api/v1/, /invitations/, /socket.io/"| BMS["bms-backend:3001"]
    Nginx -->|"/api/config/v1/"| CFG["config-api:3101"]
    Nginx -->|"/api/events/v1/"| EVT["event-api:3201"]
    Nginx -->|"/api/scheduler/v1/"| SCH["scheduler-api:3301"]
    Nginx -->|"/swagger/"| SWG["swagger-ui:8080 (swagger profile)"]
    Nginx -.->|"404 Blocked"| Block["/api/v1/internal/*\n/internal/*\n/bootstrap/v1/*"]
```

## Swagger / OpenAPI Routes
- `/swagger/` -> `swagger-ui:8080` (strips `/swagger/` prefix; enabled in staging via `swagger` profile, opt-in for production/onprem).
- `/swagger/specs/bms.json` -> `swagger-ui:8080/specs/bms.json` (mounted from `gateway/bms.json`).
- `/swagger/specs/config.json` and `/api/config/v1/openapi.json` -> `config-api:3101/openapi.json`
- `/swagger/specs/events.json` and `/api/events/v1/openapi.json` -> `event-api:3201/openapi.json`
- `/swagger/specs/scheduler.json` and `/api/scheduler/v1/openapi.json` -> `scheduler-api:3301/openapi.json`

## Key Features (`gateway/nginx/conf.d/default.conf.template`)
- Uses `resolver 127.0.0.11 valid=10s ipv6=off;` + variable-based `proxy_pass` so Nginx starts cleanly even when optional engines (`event-engine`, `scheduler-engine`) are not deployed.
- Preserves exact URI prefixes without stripping or duplicating `/api/v1`, `/api/config/v1`, `/api/events/v1`, or `/api/scheduler/v1`.
- Configures Socket.IO WebSocket upgrade (`Upgrade`, `Connection`, `proxy_buffering off`, `3600s` timeouts).
- Validate syntax anytime:
  ```bash
  docker compose exec -T nginx nginx -t
  ```
- For hosts with an existing OS-level Nginx, use `docker-compose.host-nginx.yml` + `gateway/nginx/host-nginx.conf.example`.
