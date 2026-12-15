#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

BACKUP_DIR=""
TARGET="all"
CONFIRM_PROD="false"

usage() {
  cat <<EOF
Usage: $0 --backup-dir <path> [--target <bms_db|config_engine|scheduler_engine|mongo|all>] [--confirm-production]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --backup-dir)         BACKUP_DIR="$2"; shift 2 ;;
    --target)             TARGET="$2"; shift 2 ;;
    --confirm-production) CONFIRM_PROD="true"; shift ;;
    -h|--help)            usage; exit 0 ;;
    *)                    die "Unknown argument: $1" ;;
  esac
done

[[ -n "${BACKUP_DIR}" && -d "${BACKUP_DIR}" ]] || die "Valid --backup-dir is required."
[[ -f "${BACKUP_DIR}/SHA256SUMS" ]] || die "Missing SHA256SUMS in ${BACKUP_DIR}."

load_root_env
[[ "${INFRA_MODE:-managed}" == "managed" ]] || die "Restore script applies to INFRA_MODE=managed."

if [[ "${SOCHIOT_ENV:-}" == "production" && "${CONFIRM_PROD}" != "true" ]]; then
  die "Refusing to restore into production without --confirm-production."
fi

log_info "Verifying backup integrity via SHA256SUMS..."
(cd "${BACKUP_DIR}" && sha256sum -c SHA256SUMS)

read -r -p "RESTORE WARNING: This overwrites database '${TARGET}' in env '${SOCHIOT_ENV}'. Type 'RESTORE' to continue: " ans
[[ "${ans}" == "RESTORE" ]] || die "Restore aborted."

INFRA_ENV="${SECRETS_DIR}/infra.env"
PG_USER="$(read_env_key "${INFRA_ENV}" POSTGRES_USER)"
BMS_DB="$(read_env_key "${INFRA_ENV}" BMS_DB_NAME || echo "bms_db")"
CFG_DB="$(read_env_key "${INFRA_ENV}" CONFIG_DB_NAME || echo "config_engine")"
SCH_DB="$(read_env_key "${INFRA_ENV}" SCHEDULER_DB_NAME || echo "scheduler_engine")"
MONGO_USER="$(read_env_key "${INFRA_ENV}" MONGO_INITDB_ROOT_USERNAME)"
MONGO_PASS="$(read_env_key "${INFRA_ENV}" MONGO_INITDB_ROOT_PASSWORD)"
MONGO_DB="$(read_env_key "${INFRA_ENV}" MONGO_DB || echo "device_events")"

restore_pg_db() {
  local db="$1"
  local file="${BACKUP_DIR}/pg_${db}.dump"
  [[ -f "${file}" ]] || die "Missing backup file: ${file}"
  log_info "Restoring PostgreSQL database '${db}'..."
  dc exec -T postgres pg_restore -U "${PG_USER}" --clean --if-exists --no-owner --dbname="${db}" < "${file}"
}

restore_mongo() {
  local file="${BACKUP_DIR}/mongo_${MONGO_DB}.archive.gz"
  [[ -f "${file}" ]] || die "Missing backup file: ${file}"
  log_info "Restoring MongoDB database '${MONGO_DB}'..."
  dc exec -T -e MONGO_USER="${MONGO_USER}" -e MONGO_PASS="${MONGO_PASS}" -e MONGO_DB="${MONGO_DB}" \
    mongo sh -c 'mongorestore --username "$MONGO_USER" --password "$MONGO_PASS" --authenticationDatabase admin --nsInclude "${MONGO_DB}.*" --drop --archive --gzip' \
    < "${file}"
}

case "${TARGET}" in
  bms_db)           restore_pg_db "${BMS_DB}" ;;
  config_engine)    restore_pg_db "${CFG_DB}" ;;
  scheduler_engine) restore_pg_db "${SCH_DB}" ;;
  mongo)            restore_mongo ;;
  all)
    restore_pg_db "${BMS_DB}"
    restore_pg_db "${CFG_DB}"
    restore_pg_db "${SCH_DB}"
    restore_mongo
    ;;
  *) die "Invalid --target '${TARGET}'" ;;
esac

log_info "Restore completed for '${TARGET}'. Run ./scripts/health-check.sh to verify platform state."
