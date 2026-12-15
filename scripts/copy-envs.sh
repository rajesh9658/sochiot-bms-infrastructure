#!/usr/bin/env bash
set -euo pipefail

# Copy all *.env.example templates into .env and ${SECRETS_DIR}/.
# Default mode delegates to init-env.sh (auto-generates secrets, TLS certs, LAN IP).
# Use --raw for plain 1-to-1 template copies without secret generation.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

ENV_NAME="staging"
RAW_ONLY="false"
FORCE_COPY="false"
SECRETS_DIR=""
FORWARD_ARGS=()

usage() {
  cat <<EOF
Usage: $0 [staging|production|onprem] [options]

Copies all *.env.example templates into the root .env and \${SECRETS_DIR}/
(preserving existing files unless --force is passed with --raw).

Options:
  --raw                 Copy raw *.env.example files without generating random secrets/certs
  --force               Overwrite existing target files (applies with --raw only)
  --secrets-dir <path>  Override destination secrets directory
  --profiles <csv>      Compose profiles (passed to init-env.sh)
  --host <domain_or_ip> Override NGINX_SERVER_NAME and MQTT_PUBLIC_HOST (passed to init-env.sh)
  --infra <managed|external>
  --offline
  --host-nginx
  -h, --help
EOF
}

if [[ $# -gt 0 && "${1:-}" != -* ]]; then
  ENV_NAME="$1"
  shift
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --raw)         RAW_ONLY="true"; shift ;;
    --force)       FORCE_COPY="true"; shift ;;
    --secrets-dir) SECRETS_DIR="$2"; FORWARD_ARGS+=("--secrets-dir" "$2"); shift 2 ;;
    --env)         ENV_NAME="$2"; shift 2 ;;
    -h|--help)     usage; exit 0 ;;
    *)             FORWARD_ARGS+=("$1"); shift ;;
  esac
done

case "${ENV_NAME}" in
  staging|production|onprem) ;;
  *) die "Invalid environment '${ENV_NAME}'. Must be staging, production, or onprem." ;;
esac

if [[ "${RAW_ONLY}" == "false" ]]; then
  if [[ "${FORCE_COPY}" == "true" ]]; then
    log_warn "--force only applies with --raw; running non-destructive init-env.sh instead."
  fi
  exec "${SCRIPT_DIR}/init-env.sh" --env "${ENV_NAME}" "${FORWARD_ARGS[@]}"
fi

if [[ -z "${SECRETS_DIR}" ]]; then
  SECRETS_DIR="${REPO_ROOT}/environments/${ENV_NAME}/.secrets"
fi
mkdir -p "${SECRETS_DIR}/emqx" "${SECRETS_DIR}/certs"
chmod 700 "${SECRETS_DIR}" "${SECRETS_DIR}/emqx" "${SECRETS_DIR}/certs"

copy_one() {
  local src="$1"
  local dst="$2"
  [[ -f "${src}" ]] || die "Template not found: ${src}"
  if [[ -f "${dst}" && "${FORCE_COPY}" != "true" ]]; then
    log_info "Preserved existing ${dst}"
    return 0
  fi
  cp "${src}" "${dst}"
  chmod 600 "${dst}"
  log_info "Copied ${src#"${REPO_ROOT}/"} -> ${dst#"${REPO_ROOT}/"}"
}

copy_one "${REPO_ROOT}/environments/${ENV_NAME}/.env.example" "${REPO_ROOT}/.env"
copy_one "${REPO_ROOT}/infrastructure/infra.env.example" "${SECRETS_DIR}/infra.env"
copy_one "${REPO_ROOT}/infrastructure/emqx/bootstrap-users.csv.example" "${SECRETS_DIR}/emqx/bootstrap-users.csv"
copy_one "${REPO_ROOT}/infrastructure/emqx/bootstrap-apikeys.txt.example" "${SECRETS_DIR}/emqx/bootstrap-apikeys.txt"
copy_one "${REPO_ROOT}/services/bms-backend/.env.example" "${SECRETS_DIR}/bms-backend.env"
copy_one "${REPO_ROOT}/services/config-engine/.env.example" "${SECRETS_DIR}/config-engine.env"
copy_one "${REPO_ROOT}/services/event-engine/.env.example" "${SECRETS_DIR}/event-engine.env"
copy_one "${REPO_ROOT}/services/scheduler-engine/.env.example" "${SECRETS_DIR}/scheduler-engine.env"
copy_one "${REPO_ROOT}/services/bms-backend/seed.env.example" "${SECRETS_DIR}/seed.env"

log_info "Raw template copy finished for '${ENV_NAME}'. Replace CHANGE_ME_* values before running ./scripts/validate-env.sh"
