#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_root_env

[[ -n "${SECRETS_DIR:-}" ]] || die "SECRETS_DIR is not set in .env"
[[ -d "${SECRETS_DIR}" ]] || die "SECRETS_DIR does not exist: ${SECRETS_DIR}"
[[ -n "${CERTS_DIR:-}" ]] || die "CERTS_DIR is not set in .env"

ERRORS=0
err_msg() {
  log_error "$*"
  ERRORS=$((ERRORS + 1))
}

check_no_placeholders() {
  local file="$1"
  local label="$2"
  [[ -f "${file}" ]] || { err_msg "Missing ${label} file: ${file}"; return; }
  local bad_keys
  bad_keys="$(awk -F= '/^[[:space:]]*#/ || /^[[:space:]]*$/ {next} $0 ~ /CHANGE_ME/ {print $1}' "${file}" || true)"
  if [[ -n "${bad_keys}" ]]; then
    err_msg "${label} contains unresolved CHANGE_ME placeholders in keys: $(echo "${bad_keys}" | tr '\n' ' ')"
  fi
}

check_required_keys() {
  local file="$1"
  local label="$2"
  shift 2
  [[ -f "${file}" ]] || return 0
  local k val
  for k in "$@"; do
    val="$(read_env_key "${file}" "${k}" || true)"
    case "${val}" in
      ''|'""'|"''") err_msg "${label}: required key '${k}' is missing or empty" ;;
    esac
  done
}

check_bms_credential() {
  local key="$1" alias="$2" value
  [[ -f "${BMS_ENV}" ]] || return 0
  value="$(read_env_key "${BMS_ENV}" "${key}" || true)"
  case "${value}" in
    ''|'""'|"''")
      value="$(read_env_key "${BMS_ENV}" "${alias}" || true)"
      case "${value}" in
        ''|'""'|"''") err_msg "bms-backend.env: set ${key} or ${alias} for Sochiot service login" ;;
      esac
      ;;
  esac
}

# Validate managed infra files
if [[ "${INFRA_MODE:-managed}" == "managed" ]]; then
  INFRA_ENV="${SECRETS_DIR}/infra.env"
  check_no_placeholders "${INFRA_ENV}" "infra.env"
  check_required_keys "${INFRA_ENV}" "infra.env" \
    POSTGRES_USER POSTGRES_PASSWORD POSTGRES_DB \
    BMS_DB_PASSWORD CONFIG_DB_PASSWORD SCHEDULER_DB_PASSWORD \
    MONGO_INITDB_ROOT_USERNAME MONGO_INITDB_ROOT_PASSWORD \
    MONGO_EVENT_PASSWORD MONGO_BMS_READONLY_PASSWORD REDIS_PASSWORD
  check_no_placeholders "${SECRETS_DIR}/emqx/bootstrap-users.csv" "emqx/bootstrap-users.csv"
  check_no_placeholders "${SECRETS_DIR}/emqx/bootstrap-apikeys.txt" "emqx/bootstrap-apikeys.txt"
fi

# Validate TLS certificates
for cert_file in ca.pem server-cert.pem server-key.pem; do
  [[ -f "${CERTS_DIR}/${cert_file}" ]] || err_msg "Missing TLS certificate file: ${CERTS_DIR}/${cert_file}"
done

# Validate enabled application services
if profile_enabled "swagger"; then
  check_no_placeholders "${SECRETS_DIR}/swagger.env" "swagger.env"
  check_required_keys "${SECRETS_DIR}/swagger.env" "swagger.env" SWAGGER_USERNAME SWAGGER_PASSWORD
fi

if profile_enabled "bms-backend"; then
  BMS_ENV="${SECRETS_DIR}/bms-backend.env"
  check_no_placeholders "${BMS_ENV}" "bms-backend.env"
  check_required_keys "${BMS_ENV}" "bms-backend.env" \
    PORT NODE_ENV ISA_API_GATEWAY_URL HARDWARE_API_KEY DATABASE_URL \
    MONGODB_URI REDIS_HOST REDIS_PORT RABBITMQ_URL JWT_SECRET
  check_bms_credential SOCHIOT_EMAIL USER_NAME
  check_bms_credential SOCHIOT_PASSWORD PASSWORD

  jwt_val="$(read_env_key "${BMS_ENV}" JWT_SECRET || true)"
  if [[ -n "${jwt_val}" && ${#jwt_val} -lt 32 ]]; then
    err_msg "bms-backend.env: JWT_SECRET must be at least 32 characters"
  fi
fi

if profile_enabled "config-engine"; then
  CFG_ENV="${SECRETS_DIR}/config-engine.env"
  check_no_placeholders "${CFG_ENV}" "config-engine.env"
  check_required_keys "${CFG_ENV}" "config-engine.env" \
    DATABASE_URL MQTT_BROKER_URL MQTT_USERNAME MQTT_PASSWORD \
    EMQX_ADMIN_URL EMQX_API_KEY EMQX_API_SECRET \
    CONFIG_SIGNING_SECRET CREDENTIAL_EXPORT_ENCRYPTION_KEY GATEWAY_SECRET_ENCRYPTION_KEY \
    BMS_ADAPTER_MODE BMS_AUTH_BASE_URL BMS_LOCATION_BASE_URL \
    BMS_AUTH_ISSUER BMS_AUTH_AUDIENCE BMS_SERVICE_TOKEN BMS_AUTH_INTROSPECT_PATH

  case "$(read_env_key "${CFG_ENV}" EVENT_ENGINE_INTERNAL_URL || true)" in
    ''|'""'|"''") ;;
    *) check_required_keys "${CFG_ENV}" "config-engine.env" EVENT_PROJECTION_TOKEN ;;
  esac

  if [[ "$(read_env_key "${CFG_ENV}" NODE_ENV || true)" == "production" ]]; then
    [[ "$(read_env_key "${CFG_ENV}" BMS_ADAPTER_MODE || true)" == "bms" ]] || err_msg "config-engine.env: BMS_ADAPTER_MODE must be 'bms' in production"
    [[ "$(read_env_key "${CFG_ENV}" MQTT_TLS_ENABLED || true)" == "true" ]] || err_msg "config-engine.env: MQTT_TLS_ENABLED must be 'true' in production"
    [[ "$(read_env_key "${CFG_ENV}" MQTT_ALLOW_ANONYMOUS || true)" == "false" ]] || err_msg "config-engine.env: MQTT_ALLOW_ANONYMOUS must be 'false' in production"
  fi
fi

if profile_enabled "event-engine"; then
  EVT_ENV="${SECRETS_DIR}/event-engine.env"
  check_no_placeholders "${EVT_ENV}" "event-engine.env"
  check_required_keys "${EVT_ENV}" "event-engine.env" \
    MONGODB_URI MONGO_DB REDIS_URL MQTT_BROKER_URL \
    EVENT_WORKER_MQTT_USERNAME EVENT_WORKER_MQTT_PASSWORD EVENT_PROJECTION_TOKEN \
    BMS_ADAPTER_MODE BMS_AUTH_BASE_URL BMS_LOCATION_BASE_URL \
    BMS_AUTH_ISSUER BMS_AUTH_AUDIENCE BMS_SERVICE_TOKEN BMS_AUTH_INTROSPECT_PATH
fi

if profile_enabled "scheduler-engine"; then
  SCH_ENV="${SECRETS_DIR}/scheduler-engine.env"
  check_no_placeholders "${SCH_ENV}" "scheduler-engine.env"
  check_required_keys "${SCH_ENV}" "scheduler-engine.env" \
    SCHEDULER_DATABASE_URL CONFIG_ENGINE_BASE_URL CONFIG_ENGINE_SERVICE_TOKEN \
    BMS_ADAPTER_MODE BMS_AUTH_BASE_URL BMS_LOCATION_BASE_URL \
    BMS_AUTH_ISSUER BMS_AUTH_AUDIENCE BMS_SERVICE_TOKEN BMS_AUTH_INTROSPECT_PATH
fi

# Cross-service secret alignment checks (hashed comparison, never prints secrets)
if profile_enabled "config-engine" && profile_enabled "event-engine"; then
  cfg_proj="$(read_env_key "${SECRETS_DIR}/config-engine.env" EVENT_PROJECTION_TOKEN || true)"
  evt_proj="$(read_env_key "${SECRETS_DIR}/event-engine.env" EVENT_PROJECTION_TOKEN || true)"
  if [[ -n "${cfg_proj}" && -n "${evt_proj}" ]]; then
    if [[ "$(sha256_str "${cfg_proj}")" != "$(sha256_str "${evt_proj}")" ]]; then
      err_msg "EVENT_PROJECTION_TOKEN mismatch between config-engine.env and event-engine.env"
    fi
  fi
fi

if [[ "${INFRA_MODE:-managed}" == "managed" ]]; then
  INFRA_ENV="${SECRETS_DIR}/infra.env"
  infra_redis="$(read_env_key "${INFRA_ENV}" REDIS_PASSWORD || true)"
  if profile_enabled "bms-backend" && [[ -n "${infra_redis}" ]]; then
    bms_redis="$(read_env_key "${SECRETS_DIR}/bms-backend.env" REDIS_PASSWORD || true)"
    if [[ "$(sha256_str "${infra_redis}")" != "$(sha256_str "${bms_redis}")" ]]; then
      err_msg "REDIS_PASSWORD mismatch between infra.env and bms-backend.env"
    fi
  fi
fi

if [[ "${ERRORS}" -gt 0 ]]; then
  die "Environment validation failed with ${ERRORS} error(s)."
fi

log_info "Environment validation passed (env=${SOCHIOT_ENV:-unknown}, infra=${INFRA_MODE:-managed}, profiles=${COMPOSE_PROFILES:-})."
