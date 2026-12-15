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
2. **Initialize Environment** *(copies all `*.env.example` templates, detects LAN IP, generates secrets & TLS certs)*:
   ```bash
   ./scripts/setup.sh staging --profiles full
   ```
3. **Run Fresh Migrations + Env-Driven Initial Seed (RBAC, SuperAdmin, Company/Tenant/Site & Service API Keys)**:
   Set `SUPERADMIN_EMAIL` and `SUPERADMIN_PASSWORD` in `${SECRETS_DIR}/seed.env`, then execute:
   ```bash
   ./scripts/seed-bms.sh --with-migrations
   ```
   This single idempotent command:
   - Starts `postgres` + `redis` and initializes DB roles
   - Runs `bms-migrate` (`prisma migrate deploy`)
   - Seeds the RBAC permissions catalog & 15 predefined roles (`node dist/modules/rbac/rbac.deploy.js`)
   - Creates `SUPER_ADMIN`, initial `Company` -> `Tenant` -> `Zone` -> `TenantArea` -> `Site` (plus optional role users if configured in `seed.env`)
   - Issues `CONFIG_ENGINE`, `EVENT_ENGINE`, & `SCHEDULER_ENGINE` API keys and writes them directly into `config-engine.env`, `event-engine.env`, `scheduler-engine.env`, and `bms-backend.env`

   See [21-fresh-migration-and-seeding.md](21-fresh-migration-and-seeding.md) for full variable reference.

4. **Validate & Deploy BMS Backend, Config Engine & Gateway**:
   ```bash
   ./scripts/preflight.sh
   ./scripts/deploy.sh all
   ./scripts/health-check.sh
   ```
