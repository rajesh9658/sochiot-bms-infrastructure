#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

ENV_NAME="${1:-staging}"
shift || true

log_info "Starting SochIoT BMS Infrastructure setup for environment: ${ENV_NAME}"

# 1. OS and Architecture Check
if [[ -f /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
  log_info "Detected OS: ${PRETTY_NAME:-unknown} (arch: $(uname -m))"
else
  log_warn "Could not read /etc/os-release; detected kernel $(uname -s) ($(uname -m))"
fi

# 2. Docker & Compose v2 Check (>= 2.20.0)
require_cmd docker
if ! docker info >/dev/null 2>&1; then
  die "Docker daemon is not running or current user lacks Docker socket permission."
fi

COMPOSE_VER_RAW="$(docker compose version --short 2>/dev/null || true)"
[[ -n "${COMPOSE_VER_RAW}" ]] || die "Docker Compose v2 plugin ('docker compose') is required."
COMPOSE_VER="${COMPOSE_VER_RAW#v}"
MIN_VER="2.20.0"
if [[ "$(printf '%s\n%s\n' "${MIN_VER}" "${COMPOSE_VER}" | sort -V | head -n1)" != "${MIN_VER}" ]]; then
  die "Docker Compose >= ${MIN_VER} is required (found ${COMPOSE_VER_RAW})."
fi
log_info "Verified Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null || echo 'unknown') and Compose ${COMPOSE_VER_RAW}"

# 3. Disk Space Check (require >= 10 GB free on workspace filesystem)
AVAIL_KB="$(df -Pk "${REPO_ROOT}" | awk 'NR==2 {print $4}')"
AVAIL_GB=$((AVAIL_KB / 1024 / 1024))
if [[ "${AVAIL_GB}" -lt 10 ]]; then
  log_warn "Low available disk space (${AVAIL_GB} GB free). At least 10 GB is recommended."
else
  log_info "Available disk space: ${AVAIL_GB} GB"
fi

# 4. Initialize directories & environment templates
mkdir -p "${REPO_ROOT}/logs" "${REPO_ROOT}/backups" "${REPO_ROOT}/.deploy-state"
"${SCRIPT_DIR}/init-env.sh" --env "${ENV_NAME}" "$@"

load_root_env

# 5. Port Conflict Check (informational / pre-start)
check_port_free() {
  local port="$1"
  if command -v ss >/dev/null 2>&1; then
    if ss -tuln | awk '{print $5}' | grep -qE "[:.]${port}$"; then
      log_warn "Host port ${port} appears to already be in use."
    fi
  fi
}
check_port_free "${NGINX_HTTP_PORT:-8080}"
check_port_free "${NGINX_HTTPS_PORT:-8443}"
if [[ "${INFRA_MODE:-managed}" == "managed" ]]; then
  check_port_free "${EMQX_MQTTS_PORT:-8883}"
fi

# 6. Check Docker Hub authentication status (without printing tokens)
if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
  if [[ -f "${HOME}/.docker/config.json" ]]; then
    log_info "Docker credentials file detected at ${HOME}/.docker/config.json"
  else
    log_warn "No Docker credentials detected. If images are private, run: docker login"
  fi
fi

log_info "Setup finished. Review generated files in ${SECRETS_DIR}, then run ./scripts/preflight.sh"
