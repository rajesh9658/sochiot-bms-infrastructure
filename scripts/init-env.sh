#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

ENV_NAME="staging"
INFRA_MODE="managed"
PROFILES="bms-backend,config-engine,frontend,gateway"
SECRETS_DIR=""
OFFLINE="false"
HOST_NGINX="false"
SERVER_HOST_OVERRIDE=""

usage() {
  cat <<EOF
Usage: $0 [options]
  --env <staging|production|onprem>   Target environment (default: staging)
  --infra <managed|external>          Infrastructure mode (default: managed)
  --profiles <csv>                    Compose profiles (default: bms-backend,config-engine,gateway)
  --secrets-dir <path>                Override secrets directory
  --host <domain_or_ip>               Override NGINX_SERVER_NAME and MQTT_PUBLIC_HOST (default: auto-detect LAN IP)
  --offline                           Include docker-compose.offline.yml (pull_policy: never)
  --host-nginx                        Use host Nginx override (loopback API ports)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)         ENV_NAME="$2"; shift 2 ;;
    --infra)       INFRA_MODE="$2"; shift 2 ;;
    --profiles)    PROFILES="$2"; shift 2 ;;
    --secrets-dir) SECRETS_DIR="$2"; shift 2 ;;
    --host)        SERVER_HOST_OVERRIDE="$2"; shift 2 ;;
    --offline)     OFFLINE="true"; shift ;;
    --host-nginx)  HOST_NGINX="true"; shift ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "Unknown argument: $1" ;;
  esac
done

case "${ENV_NAME}" in
  staging|production|onprem) ;;
  *) die "Invalid --env '${ENV_NAME}'. Must be staging, production, or onprem." ;;
esac

case "${INFRA_MODE}" in
  managed|external) ;;
  *) die "Invalid --infra '${INFRA_MODE}'. Must be managed or external." ;;
esac

require_cmd openssl

if [[ -z "${SECRETS_DIR}" ]]; then
  if [[ "${ENV_NAME}" == "production" && -d "/opt/sochiot" && -w "/opt/sochiot" ]]; then
    SECRETS_DIR="/opt/sochiot/secrets/production"
    SECRETS_DIR_ENV="/opt/sochiot/secrets/production"
  else
    SECRETS_DIR="${REPO_ROOT}/environments/${ENV_NAME}/.secrets"
    SECRETS_DIR_ENV="./environments/${ENV_NAME}/.secrets"
  fi
else
  SECRETS_DIR_ENV="${SECRETS_DIR}"
fi
CERTS_DIR="${SECRETS_DIR}/certs"
CERTS_DIR_ENV="${SECRETS_DIR_ENV}/certs"
EMQX_SECRETS_DIR="${SECRETS_DIR}/emqx"

mkdir -p "${SECRETS_DIR}" "${CERTS_DIR}" "${EMQX_SECRETS_DIR}"
chmod 700 "${SECRETS_DIR}" "${CERTS_DIR}" "${EMQX_SECRETS_DIR}"

gen_secret() {
  openssl rand -hex 24
}

DETECTED_HOST_IP="$(detect_host_ip || true)"
RESOLVED_LOCAL_HOST="${SERVER_HOST_OVERRIDE:-${DETECTED_HOST_IP:-localhost}}"
if [[ -n "${DETECTED_HOST_IP}" ]]; then
  log_info "Detected host LAN IPv4: ${DETECTED_HOST_IP}"
fi

# 1. Generate root .env if missing (never overwrite existing .env)
ROOT_ENV="${REPO_ROOT}/.env"
if [[ -f "${ROOT_ENV}" ]]; then
  log_info "Preserving existing ${ROOT_ENV}"
else
  compose_files="docker-compose.yml"
  if [[ "${INFRA_MODE}" == "managed" ]]; then
    compose_files="${compose_files}:docker-compose.infra.yml"
  fi
  compose_files="${compose_files}:docker-compose.${ENV_NAME}.yml"
  if [[ "${HOST_NGINX}" == "true" ]]; then
    compose_files="${compose_files}:docker-compose.host-nginx.yml"
  fi
  if [[ "${OFFLINE}" == "true" ]]; then
    compose_files="${compose_files}:docker-compose.offline.yml"
  fi

  cp "${REPO_ROOT}/environments/${ENV_NAME}/.env.example" "${ROOT_ENV}"
  sed -i.bak \
    -e "s|^INFRA_MODE=.*|INFRA_MODE=${INFRA_MODE}|" \
    -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=${compose_files}|" \
    -e "s|^COMPOSE_PROFILES=.*|COMPOSE_PROFILES=${PROFILES}|" \
    -e "s|^SECRETS_DIR=.*|SECRETS_DIR=${SECRETS_DIR_ENV}|" \
    -e "s|^CERTS_DIR=.*|CERTS_DIR=${CERTS_DIR_ENV}|" \
    "${ROOT_ENV}"
  if [[ -n "${SERVER_HOST_OVERRIDE}" || "${ENV_NAME}" == "staging" || "${ENV_NAME}" == "onprem" ]]; then
    sed -i.bak -e "s|^NGINX_SERVER_NAME=.*|NGINX_SERVER_NAME=${RESOLVED_LOCAL_HOST}|" "${ROOT_ENV}"
  fi
  if [[ "${OFFLINE}" == "true" ]]; then
    sed -i.bak -e "s|^APP_PULL_POLICY=.*|APP_PULL_POLICY=never|" "${ROOT_ENV}"
  fi
  rm -f "${ROOT_ENV}.bak"
  chmod 600 "${ROOT_ENV}"
  log_info "Created ${ROOT_ENV} (env=${ENV_NAME}, infra=${INFRA_MODE})"
fi

# Generate shared random secrets once for cross-service consistency
PG_ADMIN_PW="$(gen_secret)"
BMS_DB_PW="$(gen_secret)"
CONFIG_DB_PW="$(gen_secret)"
SCHEDULER_DB_PW="$(gen_secret)"
MONGO_ROOT_PW="$(gen_secret)"
MONGO_EVENT_PW="$(gen_secret)"
MONGO_BMS_PW="$(gen_secret)"
REDIS_PW="$(gen_secret)"
EMQX_COOKIE="$(gen_secret)"
EMQX_API_KEY="sochiot_$(openssl rand -hex 8)"
EMQX_API_SECRET="$(gen_secret)"
CFG_MQTT_PW="$(gen_secret)"
EVT_MQTT_PW="$(gen_secret)"
RMQ_PW="$(gen_secret)"
JWT_SECRET_VAL="$(openssl rand -hex 32)"
HW_API_KEY_VAL="$(gen_secret)"
CFG_SIGN_SECRET="$(openssl rand -hex 32)"
EXPORT_ENC_KEY="$(openssl rand -hex 32)"
EVT_PROJ_TOKEN="$(gen_secret)"
LEGACY_SVC_PW="$(gen_secret)"

# 2. Initialize infra.env
INFRA_ENV="${SECRETS_DIR}/infra.env"
if [[ -f "${INFRA_ENV}" ]]; then
  log_info "Preserving existing ${INFRA_ENV}"
else
  cp "${REPO_ROOT}/infrastructure/infra.env.example" "${INFRA_ENV}"
  sed -i.bak \
    -e "s|CHANGE_ME_PG_ADMIN_PASSWORD|${PG_ADMIN_PW}|g" \
    -e "s|CHANGE_ME_BMS_DB_PASSWORD|${BMS_DB_PW}|g" \
    -e "s|CHANGE_ME_CONFIG_DB_PASSWORD|${CONFIG_DB_PW}|g" \
    -e "s|CHANGE_ME_SCHEDULER_DB_PASSWORD|${SCHEDULER_DB_PW}|g" \
    -e "s|CHANGE_ME_MONGO_ROOT_PASSWORD|${MONGO_ROOT_PW}|g" \
    -e "s|CHANGE_ME_EVENT_MONGO_PASSWORD|${MONGO_EVENT_PW}|g" \
    -e "s|CHANGE_ME_MONGO_BMS_PASSWORD|${MONGO_BMS_PW}|g" \
    -e "s|CHANGE_ME_REDIS_PASSWORD|${REDIS_PW}|g" \
    -e "s|CHANGE_ME_EMQX_COOKIE|${EMQX_COOKIE}|g" \
    -e "s|CHANGE_ME_RABBITMQ_PASSWORD|${RMQ_PW}|g" \
    "${INFRA_ENV}"
  rm -f "${INFRA_ENV}.bak"
  chmod 600 "${INFRA_ENV}"
  log_info "Generated ${INFRA_ENV}"
fi

# Re-read actual infra values if infra.env already existed so new service files match!
BMS_DB_PW="$(read_env_key "${INFRA_ENV}" BMS_DB_PASSWORD || echo "${BMS_DB_PW}")"
CONFIG_DB_PW="$(read_env_key "${INFRA_ENV}" CONFIG_DB_PASSWORD || echo "${CONFIG_DB_PW}")"
SCHEDULER_DB_PW="$(read_env_key "${INFRA_ENV}" SCHEDULER_DB_PASSWORD || echo "${SCHEDULER_DB_PW}")"
MONGO_ROOT_PW="$(read_env_key "${INFRA_ENV}" MONGO_INITDB_ROOT_PASSWORD || echo "${MONGO_ROOT_PW}")"
MONGO_EVENT_PW="$(read_env_key "${INFRA_ENV}" MONGO_EVENT_PASSWORD || echo "${MONGO_EVENT_PW}")"
MONGO_BMS_PW="$(read_env_key "${INFRA_ENV}" MONGO_BMS_READONLY_PASSWORD || echo "${MONGO_BMS_PW}")"
REDIS_PW="$(read_env_key "${INFRA_ENV}" REDIS_PASSWORD || echo "${REDIS_PW}")"

# 3. Initialize EMQX bootstrap files
if [[ ! -f "${EMQX_SECRETS_DIR}/bootstrap-users.csv" ]]; then
  cp "${REPO_ROOT}/infrastructure/emqx/bootstrap-users.csv.example" "${EMQX_SECRETS_DIR}/bootstrap-users.csv"
  sed -i.bak \
    -e "s|CHANGE_ME_CONFIG_MQTT_PASSWORD|${CFG_MQTT_PW}|g" \
    -e "s|CHANGE_ME_EVENT_MQTT_PASSWORD|${EVT_MQTT_PW}|g" \
    "${EMQX_SECRETS_DIR}/bootstrap-users.csv"
  rm -f "${EMQX_SECRETS_DIR}/bootstrap-users.csv.bak"
  chmod 600 "${EMQX_SECRETS_DIR}/bootstrap-users.csv"
  log_info "Generated ${EMQX_SECRETS_DIR}/bootstrap-users.csv"
fi

if [[ ! -f "${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt" ]]; then
  cp "${REPO_ROOT}/infrastructure/emqx/bootstrap-apikeys.txt.example" "${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt"
  sed -i.bak \
    -e "s|CHANGE_ME_EMQX_API_KEY|${EMQX_API_KEY}|g" \
    -e "s|CHANGE_ME_EMQX_API_SECRET|${EMQX_API_SECRET}|g" \
    "${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt"
  rm -f "${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt.bak"
  chmod 600 "${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt"
  log_info "Generated ${EMQX_SECRETS_DIR}/bootstrap-apikeys.txt"
fi

# 4. Initialize service env files (preserving existing files)
BMS_ENV="${SECRETS_DIR}/bms-backend.env"
if [[ ! -f "${BMS_ENV}" ]]; then
  cp "${REPO_ROOT}/services/bms-backend/.env.example" "${BMS_ENV}"
  sed -i.bak \
    -e "s|CHANGE_ME_HARDWARE_API_KEY|${HW_API_KEY_VAL}|g" \
    -e "s|CHANGE_ME_BMS_DB_PASSWORD|${BMS_DB_PW}|g" \
    -e "s|CHANGE_ME_MONGO_BMS_PASSWORD|${MONGO_BMS_PW}|g" \
    -e "s|CHANGE_ME_REDIS_PASSWORD|${REDIS_PW}|g" \
    -e "s|CHANGE_ME_JWT_SECRET_MIN_32_CHARS|${JWT_SECRET_VAL}|g" \
    -e "s|CHANGE_ME_LEGACY_SERVICE_PASSWORD|${LEGACY_SVC_PW}|g" \
    "${BMS_ENV}"
  rm -f "${BMS_ENV}.bak"
  chmod 600 "${BMS_ENV}"
  log_info "Generated ${BMS_ENV} (review FRONTEND_URL, service API keys, and legacy Sochiot login settings)"
fi

CFG_ENV="${SECRETS_DIR}/config-engine.env"
EVT_ENV="${SECRETS_DIR}/event-engine.env"
# A newly created peer must use the projection token already configured by the other engine.
if [[ ! -f "${CFG_ENV}" || ! -f "${EVT_ENV}" ]]; then
  existing_projection_token="$(read_env_key "${CFG_ENV}" EVENT_PROJECTION_TOKEN || true)"
  if [[ -z "${existing_projection_token}" ]]; then
    existing_projection_token="$(read_env_key "${EVT_ENV}" EVENT_PROJECTION_TOKEN || true)"
  fi
  EVT_PROJ_TOKEN="${existing_projection_token:-${EVT_PROJ_TOKEN}}"
fi
evt_proj_token_replacement="$(printf '%s' "${EVT_PROJ_TOKEN}" | sed 's/[&|\\]/\\&/g')"

if [[ ! -f "${CFG_ENV}" ]]; then
  cp "${REPO_ROOT}/services/config-engine/.env.example" "${CFG_ENV}"
  sed -i.bak \
    -e "s|^MQTT_PUBLIC_HOST=.*|MQTT_PUBLIC_HOST=${RESOLVED_LOCAL_HOST}|" \
    -e "s|CHANGE_ME_CONFIG_DB_PASSWORD|${CONFIG_DB_PW}|g" \
    -e "s|CHANGE_ME_CONFIG_MQTT_PASSWORD|${CFG_MQTT_PW}|g" \
    -e "s|CHANGE_ME_EMQX_API_KEY|${EMQX_API_KEY}|g" \
    -e "s|CHANGE_ME_EMQX_API_SECRET|${EMQX_API_SECRET}|g" \
    -e "s|CHANGE_ME_CONFIG_SIGNING_SECRET_MIN_32_CHARS|${CFG_SIGN_SECRET}|g" \
    -e "s|CHANGE_ME_EXPORT_KEY_MIN_32_CHARS|${EXPORT_ENC_KEY}|g" \
    -e "s|CHANGE_ME_EVENT_PROJECTION_TOKEN|${evt_proj_token_replacement}|g" \
    "${CFG_ENV}"
  if [[ "${INFRA_MODE}" == "managed" ]]; then
    mqtt_public_port="$(read_env_key "${ROOT_ENV}" EMQX_MQTTS_PORT || true)"
    mqtt_public_port="$(printf '%s' "${mqtt_public_port:-8883}" | sed 's/[&|\\]/\\&/g')"
    sed -i.bak -e "s|^MQTT_PORT=.*|MQTT_PORT=${mqtt_public_port}|" "${CFG_ENV}"
  fi
  rm -f "${CFG_ENV}.bak"
  chmod 600 "${CFG_ENV}"
  log_info "Generated ${CFG_ENV} (review BMS_SERVICE_TOKEN)"
fi

if [[ ! -f "${EVT_ENV}" ]]; then
  cp "${REPO_ROOT}/services/event-engine/.env.example" "${EVT_ENV}"
  sed -i.bak \
    -e "s|CHANGE_ME_MONGO_ROOT_PASSWORD|${MONGO_ROOT_PW}|g" \
    -e "s|CHANGE_ME_EVENT_MONGO_PASSWORD|${MONGO_EVENT_PW}|g" \
    -e "s|CHANGE_ME_REDIS_PASSWORD|${REDIS_PW}|g" \
    -e "s|CHANGE_ME_EVENT_MQTT_PASSWORD|${EVT_MQTT_PW}|g" \
    -e "s|CHANGE_ME_EVENT_PROJECTION_TOKEN|${evt_proj_token_replacement}|g" \
    "${EVT_ENV}"
  rm -f "${EVT_ENV}.bak"
  chmod 600 "${EVT_ENV}"
  log_info "Generated ${EVT_ENV} (review BMS_SERVICE_TOKEN, CONFIG_ENGINE_SERVICE_TOKEN)"
fi

SCH_ENV="${SECRETS_DIR}/scheduler-engine.env"
if [[ ! -f "${SCH_ENV}" ]]; then
  cp "${REPO_ROOT}/services/scheduler-engine/.env.example" "${SCH_ENV}"
  sed -i.bak \
    -e "s|CHANGE_ME_SCHEDULER_DB_PASSWORD|${SCHEDULER_DB_PW}|g" \
    "${SCH_ENV}"
  rm -f "${SCH_ENV}.bak"
  chmod 600 "${SCH_ENV}"
  log_info "Generated ${SCH_ENV} (review BMS_SERVICE_TOKEN, CONFIG_ENGINE_SERVICE_TOKEN)"
fi

SEED_ENV="${SECRETS_DIR}/seed.env"
if [[ ! -f "${SEED_ENV}" ]]; then
  cp "${REPO_ROOT}/services/bms-backend/seed.env.example" "${SEED_ENV}"
  chmod 600 "${SEED_ENV}"
  log_info "Generated ${SEED_ENV} (set SUPERADMIN_EMAIL and SUPERADMIN_PASSWORD before running ./scripts/seed-bms.sh)"
fi

# 5. Generate self-signed / internal CA TLS certificates if missing
if [[ ! -f "${CERTS_DIR}/ca.pem" || ! -f "${CERTS_DIR}/server-cert.pem" || ! -f "${CERTS_DIR}/server-key.pem" ]]; then
  SERVER_CN="$(read_env_key "${ROOT_ENV}" NGINX_SERVER_NAME || echo "localhost")"
  SAN_LIST="DNS:emqx,DNS:nginx,DNS:localhost,IP:127.0.0.1"
  if is_ipv4 "${SERVER_CN}"; then
    [[ "${SERVER_CN}" != "127.0.0.1" ]] && SAN_LIST="${SAN_LIST},IP:${SERVER_CN}"
  elif [[ "${SERVER_CN}" != "localhost" && "${SERVER_CN}" != "nginx" && "${SERVER_CN}" != "emqx" ]]; then
    SAN_LIST="${SAN_LIST},DNS:${SERVER_CN}"
  fi
  if [[ -n "${DETECTED_HOST_IP}" && "${DETECTED_HOST_IP}" != "${SERVER_CN}" ]]; then
    SAN_LIST="${SAN_LIST},IP:${DETECTED_HOST_IP}"
  fi
  (
    cd "${CERTS_DIR}"
    cat > ext.cnf <<EOF
subjectAltName=${SAN_LIST}
EOF
    openssl genrsa -out ca-key.pem 2048 2>/dev/null
    MSYS_NO_PATHCONV=1 openssl req -x509 -new -nodes -key ca-key.pem -sha256 -days 1825 \
      -subj "/CN=SochIoT-${ENV_NAME}-Internal-CA" -out ca.pem
    openssl genrsa -out server-key.pem 2048 2>/dev/null
    MSYS_NO_PATHCONV=1 openssl req -new -key server-key.pem -subj "/CN=${SERVER_CN}" \
      -out server.csr
    openssl x509 -req -in server.csr -CA ca.pem \
      -CAkey ca-key.pem -CAcreateserial -out server-cert.pem \
      -days 825 -sha256 -extfile ext.cnf
    rm -f server.csr ca.srl ext.cnf
    chmod 600 ca-key.pem server-key.pem
    chmod 644 ca.pem server-cert.pem
  )
  log_info "Generated internal TLS certificates in ${CERTS_DIR} (replace with CA-signed certs for public production)."
fi

bash "${SCRIPT_DIR}/swagger-auth.sh"
log_info "Initialization complete. Next: populate issued BMS service API keys, then run ./scripts/validate-env.sh"
