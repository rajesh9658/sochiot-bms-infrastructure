# 21 — Fresh Migration & Environment-Driven Initial Seeding

This guide covers running a **clean, fresh database migration + initial seed** from zero state using **only** this infrastructure repository and Docker Hub images—with **every credential, organization, site, and optional user driven by environment variables**.

---

## 1. What Gets Seeded & Where It Comes From

All seed inputs are stored in the git-ignored file `${SECRETS_DIR}/seed.env` (initialized from [services/bms-backend/seed.env.example](file:///F:/Sochiot%20Projects/sochiot-bms-infrastructure/services/bms-backend/seed.env.example)).

| Seed Step | Mechanism | What It Creates (Idempotent) | Source / Image Tooling |
|---|---|---|---|
| **1. DB Roles & Schemas** | `infrastructure/postgres/init-roles.sh` | `bms_db` (`bms_user`), `config_engine` (`config_engine`), `scheduler_engine` (`scheduler_engine`) | Managed PostgreSQL 16.8 |
| **2. BMS Schema Migration** | `docker compose run --rm --no-deps bms-migrate` (`npx prisma migrate deploy`) | All BMS tables & `_prisma_migrations` | `raj967/sochiot-bms-backend:latest` |
| **3. RBAC Permissions & Roles** | `node dist/modules/rbac/rbac.deploy.js` | Full permission registry, 15 predefined roles (`SUPER_ADMIN`, `ADMIN`, `MANAGER`, `OPERATOR`, `VIEWER`, etc.), Redis cache flush | Compiled inside `raj967/sochiot-bms-backend:latest` |
| **4. SuperAdmin + Org Hierarchy + Service Keys** | `./scripts/seed-bms.sh` (reads `${SECRETS_DIR}/seed.env`) | `Company` -> `Tenant` -> `Zone` -> `TenantArea` -> `Site`, `SUPER_ADMIN` user, optional role users, and `CONFIG_ENGINE`, `EVENT_ENGINE`, `SCHEDULER_ENGINE` service API keys | `scripts/seed-bms.sh` + `/app/dist` |
| **5. Engine Migrations / Bootstrap** | `config-migrate`, `event-bootstrap`, `scheduler-migrate` | `config_engine` (39 tables), MongoDB `device_events` collections/validators/indexes, `scheduler_engine` schema | Respective Docker Hub images |

> **Why not `npm run db:seed` or `npm run create-superadmin` inside the container?**
> In `ismartaccess_bms_backend/Dockerfile`, `src/` and `scripts/` are excluded from the runtime image (only `dist/`, `prisma/`, and `prisma.config.ts` are copied). Because `prisma/seed.ts` imports `../src/...` and `create-superadmin.ts` lives under `scripts/`, those npm scripts only run inside a source checkout. [scripts/seed-bms.sh](file:///F:/Sochiot%20Projects/sochiot-bms-infrastructure/scripts/seed-bms.sh) executes directly against the compiled `/app/dist/` modules inside `raj967/sochiot-bms-backend:latest`.
>
> *(Note: Device Templates & Canonical Telemetry Tags in `ismartaccess_bms_backend/scripts/seed-device-templates-and-tags.ts` are also source-repo-only unless compiled into `dist/` in a future backend image build.)*

---

## 2. Environment Variables (`seed.env`)

All inputs come from `${SECRETS_DIR}/seed.env` (never committed):

| Variable | Req/Opt | Purpose |
|---|---|---|
| `SUPERADMIN_NAME` | Opt (`Super Administrator`) | Display name of the initial `SUPER_ADMIN` |
| `SUPERADMIN_EMAIL` | **Required** | Login email for `SUPER_ADMIN` |
| `SUPERADMIN_PASSWORD` | **Required** | Seeding accepts a nonempty password of any length and character mix. Rerunning the seed resets the matching SuperAdmin account to this password. |
| `CONFIRM_SUPERADMIN` | **Required (`true`)** | Explicit non-local safety confirmation |
| `SEED_COMPANY_NAME`, `SEED_COMPANY_CODE`, `SEED_COMPANY_EMAIL` | Opt | Root `Company` record (`SOCHIOT_HQ`) |
| `SEED_TENANT_NAME`, `SEED_TENANT_EMAIL` | Opt | Initial `Tenant` linked to `Company` |
| `SEED_ZONE_NAME`, `SEED_TENANT_AREA_NAME`, `SEED_SITE_NAME` | Opt | Initial `Zone` -> `TenantArea` -> `Site` hierarchy |
| `SEED_ISSUE_SERVICE_KEYS` | Opt (`true`) | Generates `CONFIG_ENGINE` (`bms_cfg_...`), `EVENT_ENGINE` (`bms_evt_...`), and `SCHEDULER_ENGINE` (`bms_sch_...`) API keys in `api_keys` and writes them directly into `config-engine.env`, `event-engine.env`, `scheduler-engine.env`, and `bms-backend.env` without echoing secrets |
| `SEED_ADMIN_EMAIL` / `SEED_ADMIN_PASSWORD` *(and `MANAGER`, `OPERATOR`, `VIEWER`)* | Opt | Created **only** when both email and password are non-empty |

---

## 3. One-Command Fresh Migration & Initial Seed Sequence

```bash
# 1. Initialize environment and secrets templates (if not already done)
./scripts/setup.sh staging

# 2. Edit ${SECRETS_DIR}/seed.env to set SUPERADMIN_EMAIL, SUPERADMIN_PASSWORD, and org/site names

# 3. Run fresh DB migrations + RBAC + SuperAdmin + Company/Tenant/Site + Service API Keys in one shot:
./scripts/seed-bms.sh --with-migrations

# 4. Start all enabled services (BMS Backend -> Config Engine -> Gateway/Swagger)
./scripts/preflight.sh
./scripts/deploy.sh all
./scripts/health-check.sh
```

To re-issue/rotate the generated `CONFIG_ENGINE`, `EVENT_ENGINE`, and `SCHEDULER_ENGINE` service API keys later:
```bash
./scripts/seed-bms.sh --rotate-service-keys
```
