# 15 — Troubleshooting

| Symptom | Diagnosis | Resolution |
|---|---|---|
| `docker compose up` fails trying to pull `event-engine` or `scheduler-engine` | Profile enabled for an image not yet pushed to Docker Hub | Set `COMPOSE_PROFILES=bms-backend,config-engine,gateway` in `.env` until Priority 3/4 images are pushed |
| `config-api` `/ready` returns `503` (`bmsAuth` or `bmsLocation` false) | `BMS_SERVICE_TOKEN` invalid/missing or `BMS_AUTH_INTROSPECT_PATH` unset | Ensure `BMS_AUTH_INTROSPECT_PATH=/api/v1/internal/auth/introspect` and `BMS_SERVICE_TOKEN` is an active `CONFIG_ENGINE` key in BMS |
| `config-migrate` fails with `Could not locate Prisma CLI package` | `config-engine` image built without `prisma` in runtime stage | Rebuild `raj967/sochiot-config-engine:latest` after copying `node_modules/prisma` into runtime stage (see [06-docker-readiness-audit.md](audit/06-docker-readiness-audit.md)) |
| `bms-backend` exits on boot with MongoDB connection error | `MONGODB_URI` unreachable or wrong credentials (`connectMongo()` runs unconditionally at boot) | Verify `mongo` is healthy and `bms_readonly` user exists (`infrastructure/mongo/init-users.sh`) |
| `nginx` returns `502` on `/api/events/v1/` | `event-engine` profile not deployed yet | Expected when Priority 3 is not yet started; deploy `event-engine` when ready |
| Browser drops refresh cookies over plain HTTP | `NODE_ENV=production` sets `Secure: true` on cookies | Terminate HTTPS on Nginx (`:443`/`:8443`), or use `NODE_ENV=development` on isolated HTTP-only staging |
