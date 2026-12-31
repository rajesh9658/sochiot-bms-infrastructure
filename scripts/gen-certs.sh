#!/usr/bin/env bash
set -euo pipefail

# Generate internal CA and server TLS certificates into ${CERTS_DIR}
# using NGINX_SERVER_NAME (.env) and MQTT_PUBLIC_HOST (config-engine.env).
# Existing certificates are preserved unless --force is passed.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

FORCE="false"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)   FORCE="true"; shift ;;
    -h|--help) echo "Usage: $0 [--force]"; exit 0 ;;
    *)         die "Unknown argument: $1" ;;
  esac
done

load_root_env
require_cmd openssl

[[ -n "${CERTS_DIR:-}" ]] || die "CERTS_DIR is not set in .env"
mkdir -p "${CERTS_DIR}"
chmod 700 "${CERTS_DIR}"

if [[ "${FORCE}" != "true" && -f "${CERTS_DIR}/ca.pem" && -f "${CERTS_DIR}/server-cert.pem" && -f "${CERTS_DIR}/server-key.pem" ]]; then
  log_info "Preserving existing TLS certificates in ${CERTS_DIR} (pass --force to regenerate)."
  exit 0
fi

ENV_NAME="${SOCHIOT_ENV:-production}"
SERVER_CN="${NGINX_SERVER_NAME:-localhost}"
DETECTED_HOST_IP="$(detect_host_ip || true)"
MQTT_HOST=""
if [[ -n "${SECRETS_DIR:-}" && -f "${SECRETS_DIR}/config-engine.env" ]]; then
  MQTT_HOST="$(read_env_key "${SECRETS_DIR}/config-engine.env" MQTT_PUBLIC_HOST || true)"
fi

SAN_LIST="DNS:emqx,DNS:nginx,DNS:localhost,IP:127.0.0.1"
append_san() {
  local val="$1"
  [[ -n "${val}" ]] || return 0
  if is_ipv4 "${val}"; then
    [[ "${SAN_LIST}" == *"IP:${val}"* ]] || SAN_LIST="${SAN_LIST},IP:${val}"
  else
    [[ "${SAN_LIST}" == *"DNS:${val}"* ]] || SAN_LIST="${SAN_LIST},DNS:${val}"
  fi
}

append_san "${SERVER_CN}"
[[ "${MQTT_HOST}" != *"CHANGE_ME"* ]] && append_san "${MQTT_HOST}"
append_san "${DETECTED_HOST_IP}"

(
  cd "${CERTS_DIR}"
  printf 'subjectAltName=%s\n' "${SAN_LIST}" > ext.cnf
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

log_info "Generated internal TLS certificates in ${CERTS_DIR} (CN=${SERVER_CN}; SAN=${SAN_LIST})."
log_info "For public production TLS, replace ca.pem, server-cert.pem, server-key.pem with CA-signed certs if not terminating TLS on host Nginx."
