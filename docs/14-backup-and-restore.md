# 14 — Backup and Restore

## Backup (`scripts/backup.sh`)
Creates a timestamped, SHA-256 verified archive containing:
- `pg_bms_db.dump`, `pg_config_engine.dump`, `pg_scheduler_engine.dump` (`pg_dump -Fc`)
- `mongo_device_events.archive.gz` (`mongodump --archive --gzip`)
- `emqx_data.tar.gz` (`/opt/emqx/data`)
- `redis_data.tar.gz` (`/data`)

```bash
./scripts/backup.sh
# Or with custom directory & retention:
BACKUP_ROOT=/opt/sochiot/backups BACKUP_RETENTION_DAYS=30 ./scripts/backup.sh
```

## Restore (`scripts/restore.sh`)
Verifies `SHA256SUMS` before touching databases and requires explicit confirmation (`--confirm-production` in production + typing `RESTORE`):

```bash
./scripts/restore.sh --backup-dir backups/staging/20261214T120000Z --target all
# Single database:
./scripts/restore.sh --backup-dir /opt/sochiot/backups/production/20261214T120000Z --target config_engine --confirm-production
```
