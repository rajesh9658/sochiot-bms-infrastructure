# 03 — First Installation

```mermaid
flowchart TD
    A["1. Clone sochiot-bms-infrastructure"] --> B["2. docker login (read-only PAT)"]
    B --> C["3. ./scripts/setup.sh <env>"]
    C --> D["4. Deploy bms-backend (Priority 1)"]
    D --> E["5. Seed RBAC, SuperAdmin & Service API Keys"]
    E --> F["6. Set BMS_SERVICE_TOKEN in config-engine.env"]
    F --> G["7. ./scripts/preflight.sh && ./scripts/deploy.sh config-engine"]
    G --> H["8. ./scripts/health-check.sh"]
```

## Step-by-Step First Install

1. **Clone & Login**:
   ```bash
   git clone https://github.com/rajesh9658/sochiot-bms-infrastructure.git
   cd sochiot-bms-infrastructure
   docker login
   ```
2. **Initialize Environment**:
   ```bash
   ./scripts/setup.sh staging
   ```
3. **Start Managed Infra + Priority 1 (`bms-backend`)**:
   Review `environments/staging/.secrets/bms-backend.env` (set `FRONTEND_URL`, and temporary placeholder or skip `CONFIG_ENGINE_API_KEY` until issued — note `CONFIG_ENGINE_API_KEY` is optional in Zod until proxy calls are made; replace any `CHANGE_ME` first!).
   ```bash
   ./scripts/deploy.sh bms-backend
   ```
4. **Bootstrap BMS RBAC & SuperAdmin**:
   ```bash
   docker compose exec -T bms-backend node -e "console.log('ready')"
   docker compose run --rm --no-deps bms-backend npm run rbac:deploy
   ```
   Create SuperAdmin (`SUPERADMIN_EMAIL` / `SUPERADMIN_PASSWORD` passed via temporary env, never committed):
   ```bash
   docker compose run --rm --no-deps \
     -e SUPERADMIN_EMAIL=admin@example.com \
     -e SUPERADMIN_PASSWORD='<strong-password>' \
     -e CONFIRM_SUPERADMIN=true \
     bms-backend npm run create-superadmin -- --confirm
   ```
5. **Issue Service API Keys in BMS Backend** (via `/api/v1/api-keys` using SuperAdmin JWT) for `CONFIG_ENGINE` (and `EVENT_ENGINE` when ready), then place the issued `bms_cfg_...` key into `BMS_SERVICE_TOKEN` in `config-engine.env` (and `CONFIG_ENGINE_API_KEY` in `bms-backend.env`).
6. **Validate & Deploy Priority 2 (`config-engine`)**:
   ```bash
   ./scripts/preflight.sh
   ./scripts/deploy.sh config-engine
   ./scripts/health-check.sh
   ```
