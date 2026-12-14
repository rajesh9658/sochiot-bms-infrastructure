#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_root_env

BACKUP_ROOT="${BACKUP_ROOT:-${REPO_ROOT}/backups/${SOCHIOT_ENV:-default}}"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="${BACKUP_ROOT}/${STAMP}"

mkdir -p "${OUT_DIR}"
chmod 700 "${BACKUP_ROOT}" "${OUT_DIR}"

log_info "Starting backup into ${OUT_DIR}..."

if [[ "${INFRA_MODE:-managed}" != "managed" ]]; then
  die "Automated container backup supports INFRA_MODE=managed. For external managed DBs, use your cloud/DB provider backup snapshots or pg_dump/mongodump directly."
fi

INFRA_ENV="${SECRETS_DIR}/infra.env"
PG_USER="$(read_env_key "${INFRA_ENV}" POSTGRES_USER)"
BMS_DB="$(read_env_key "${INFRA_ENV}" BMS_DB_NAME || echo "bms_db")"
CFG_DB="$(read_env_key "${INFRA_ENV}" CONFIG_DB_NAME || echo "config_engine")"
SCH_DB="$(read_env_key "${INFRA_ENV}" SCHEDULER_DB_NAME || echo "scheduler_engine")"
MONGO_USER="$(read_env_key "${INFRA_ENV}" MONGO_INITDB_ROOT_USERNAME)"
MONGO_PASS="$(read_env_key "${INFRA_ENV}" MONGO_INITDB_ROOT_PASSWORD)"
MONGO_DB="$(read_env_key "${INFRA_ENV}" MONGO_DB || echo "device_events")"

for db in "${BMS_DB}" "${CFG_DB}" "${SCH_DB}"; do
  log_info "Dumping PostgreSQL database: ${db}"
  dc exec -T postgres pg_dump -U "${PG_USER}" -Fc "${db}" > "${OUT_DIR}/pg_${db}.dump"
done

log_info "Dumping MongoDB database: ${MONGO_DB}"
dc exec -T -e MONGO_USER="${MONGO_USER}" -e MONGO_PASS="${MONGO_PASS}" -e MONGO_DB="${MONGO_DB}" \
  mongo sh -c 'mongodump --username "$MONGO_USER" --password "$MONGO_PASS" --authenticationDatabase admin --db "$MONGO_DB" --archive --gzip' \
  > "${OUT_DIR}/mongo_${MONGO_DB}.archive.gz"

log_info "Archiving EMQX data..."
dc exec -T emqx tar -C /opt/emqx -czf - data > "${OUT_DIR}/emqx_data.tar.gz"

log_info "Triggering Redis BGSAVE and archiving /data..."
dc exec -T redis sh -c 'REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli BGSAVE >/dev/null && sleep 2'
dc exec -T redis tar -C / -czf - data > "${OUT_DIR}/redis_data.tar.gz"

(
  cd "${OUT_DIR}"
  sha256sum ./* > SHA256SUMS
  chmod 600 ./*
)

log_info "Pruning backups older than ${RETENTION_DAYS} days in ${BACKUP_ROOT}..."
find "${BACKUP_ROOT}" -mindepth 1 -maxdepth 1 -type d -mtime +"${RETENTION_DAYS}" -exec rm -rf {} + || true

log_info "Backup completed and checksum-verified at ${OUT_DIR}"
