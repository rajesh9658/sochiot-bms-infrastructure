# 01 — Workspace Inventory

## Scope Clarification
Per operator instruction, deployment scope is strictly:
1. `F:\Sochiot Projects\ismartaccess_bms_backend` (`bms-backend`)
2. `F:\Sochiot Projects\Bms_config_engine` (`config-engine`, `device-event-engine`, `scheduler-engine`, `contracts`, `infra`)

Other sibling repositories present in `F:\Sochiot Projects\` (`ismartaccess-frontend-v2`, `isa-audit-trail`, `isa-config-engine`, `ismartaccess-event-engine-backend`, `ismartaccess-job-scheduler-service`, `ismartaccess-view-engine-backend`) were observed during initial directory discovery and explicitly excluded from this deployment scope.

---

## Repository Inventory

| Repository | Role | Runtime & Package Manager | Build Command | Entry Points | Status |
|---|---|---|---|---|---|
| `ismartaccess_bms_backend` | Core BMS API, Auth/RBAC, Location/Site hierarchy, Telemetry Rollup, Socket.IO, Reports, Engine Proxy | Node.js 22 (`node:22-alpine`), `npm` (`package-lock.json`) | `npm run build` (`tsc` + Prisma client copy) | `node dist/index.js` (`PROCESS_ROLE=all\|web\|worker`); migrate: `npx prisma migrate deploy` | VERIFIED |
| `Bms_config_engine` / `contracts` | Shared `@sochiot/contracts` Zod validators, RFC 8785 canonicalizer, OpenAPI 3.1 spec | Node.js `>=22.0.0`, `npm` workspaces | `npm --workspace @sochiot/contracts run build` | Library imported by `config-engine`, `device-event-engine`, `scheduler-engine` | VERIFIED |
| `Bms_config_engine` / `config-engine` | Hardware registry, pre-provisioned & claim onboarding, templates, releases, MQTT delivery, EMQX broker admin | Node.js 22 (`node:22-alpine`), `npm` workspaces | `npm --workspace=@sochiot/contracts run build && npm --workspace=@sochiot/config-engine run prisma:generate && npm --workspace=@sochiot/config-engine run build` | API: `node config-engine/dist/api/index.js` (`:3101`)<br>Worker: `node config-engine/dist/worker/index.js` (`:3102`)<br>Migrate: `node config-engine/dist/infra/db/migrate.js` | VERIFIED |
| `Bms_config_engine` / `device-event-engine` | MQTT telemetry ingestion, L1/L2/L3 mapping cache, Redis Streams batch writer, MongoDB storage & query API | Node.js 22 (`node:22-alpine`), `npm` workspaces | `npm --workspace=@sochiot/contracts run build && npm --workspace=@sochiot/device-event-engine run build` | API: `node device-event-engine/dist/api/index.js` (`:3201`)<br>Worker: `node device-event-engine/dist/worker/index.js` (`:3202`)<br>Batch Writer: `node device-event-engine/dist/worker/batch-writer.js` (`:3203`)<br>Bootstrap: `node device-event-engine/dist/infra/mongo/bootstrap.js` | VERIFIED |
| `Bms_config_engine` / `scheduler-engine` | Scheduled config rollouts & commands via Config Engine | Node.js 22 (`node:22-alpine`), `npm` workspaces | `npm --workspace=@sochiot/contracts run build && npm --workspace=@sochiot/scheduler-engine run prisma:generate && npm --workspace=@sochiot/scheduler-engine run build` | API: `node scheduler-engine/dist/api/index.js` (`:3301`)<br>Worker: `node scheduler-engine/dist/worker/index.js` (`:3302`)<br>Migrate: `node scheduler-engine/dist/infra/db/migrate.js` | VERIFIED |

---

## Supporting Evidence Paths

- **BMS Backend**:
  - `ismartaccess_bms_backend/package.json` — scripts, Node dependencies (`express` 5.2.1, `@prisma/client` 7.8.0, `prisma` 7.8.0, `ioredis` 5.11.1, `mongoose` 9.7.0, `amqplib` 2.0.1, `socket.io` 4.8.3) [VERIFIED].
  - `ismartaccess_bms_backend/Dockerfile` — `node:22-alpine` multi-stage build, non-root `USER node`, `EXPOSE 3001`, `CMD ["node", "dist/index.js"]` [VERIFIED].
  - `ismartaccess_bms_backend/src/index.ts` — `PROCESS_ROLE` (`all`, `web`, `worker`), startup DB/Redis/Mongo connections, graceful shutdown [VERIFIED].
- **Bms_config_engine Monorepo**:
  - `Bms_config_engine/package.json` — npm workspaces (`contracts`, `config-engine`, `device-event-engine`, `scheduler-engine`), `"node": ">=22.0.0"` [VERIFIED].
  - `Bms_config_engine/config-engine/Dockerfile` — `node:22-alpine`, `EXPOSE 3101 3102` [VERIFIED].
  - `Bms_config_engine/device-event-engine/Dockerfile` — `node:22-alpine`, `EXPOSE 3201 3202` (note: batch-writer uses `3203`) [VERIFIED].
  - `Bms_config_engine/scheduler-engine/Dockerfile` — `node:22-alpine`, `EXPOSE 3301 3302` [VERIFIED].
  - `Bms_config_engine/docker-compose.yml` & `docker-compose.release.yml` — existing reference service definitions (`postgres:18-alpine`, `mongo:8.0.6`, `redis:7-alpine`, `emqx/emqx:5.8.6`, `nginx:alpine`) [VERIFIED].
