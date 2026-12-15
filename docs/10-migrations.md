# 10 — Migrations

## Controlled Migration Execution
Migrations NEVER run automatically inside API/worker containers on replica boot. Every migration runs as a one-shot job (`restart: "no"`) gated on database health before runtime containers start:

| Service | Command | Tooling |
|---|---|---|
| `bms-migrate` | `docker compose run --rm --no-deps bms-migrate` (`npx prisma migrate deploy`) | Prisma 7.8 CLI |
| `config-migrate` | `docker compose run --rm --no-deps config-migrate` (`node config-engine/dist/infra/db/migrate.js`) | Prisma 7.10 CLI + 39-table baseline verify |
| `event-bootstrap` | `docker compose run --rm --no-deps event-bootstrap` (`node device-event-engine/dist/infra/mongo/bootstrap.js`) | MongoDB native driver (`$jsonSchema` + indexes) |
| `scheduler-migrate` | `docker compose run --rm --no-deps scheduler-migrate` (`node scheduler-engine/dist/infra/db/migrate.js`) | Prisma 7.10 CLI + schema verify |

## Fresh Initial Seeding
After fresh migrations on a new database, run the environment-driven seed pipeline (RBAC, SuperAdmin, Company/Tenant/Site, and Service API Keys):
```bash
./scripts/seed-bms.sh --with-migrations
```
See [21-fresh-migration-and-seeding.md](21-fresh-migration-and-seeding.md) for all `seed.env` variables.

## Rules
- Never run `prisma migrate dev` or `prisma migrate reset` in staging, production, or on-prem.
- Take a backup (`./scripts/backup.sh`) before applying schema changes in production.
- See [docs/audit/05-database-and-migration-audit.md](audit/05-database-and-migration-audit.md) & [06-docker-readiness-audit.md](audit/06-docker-readiness-audit.md) for current Dockerfile Prisma CLI requirements on `config-engine` and `scheduler-engine`.
