#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_root_env

log_info "Running preflight checks..."

# 1. Validate environment variables & secrets
"${SCRIPT_DIR}/validate-env.sh"

# 2. Validate Docker Compose syntax & interpolation
dc config --quiet || die "docker compose config failed."
log_info "Docker Compose configuration syntax and interpolation verified."

# 3. Verify image availability
check_image_ref() {
  local ref="$1"
  if [[ "${APP_PULL_POLICY:-always}" == "never" ]]; then
    docker image inspect "${ref}" >/dev/null 2>&1 || die "Offline mode: local image missing: ${ref}. Run ./scripts/offline-import.sh"
    log_info "Offline image present locally: ${ref}"
  else
    if docker manifest inspect "${ref}" >/dev/null 2>&1; then
      log_info "Registry image reachable: ${ref}"
    else
      log_warn "Could not inspect registry manifest for ${ref} (may require 'docker login' or image push)."
    fi
  fi
}

profile_enabled "bms-backend" && check_image_ref "${BMS_BACKEND_IMAGE:-raj967/sochiot-bms-backend}:${BMS_BACKEND_TAG:-latest}"
profile_enabled "config-engine" && check_image_ref "${CONFIG_ENGINE_IMAGE:-raj967/sochiot-config-engine}:${CONFIG_ENGINE_TAG:-latest}"
profile_enabled "event-engine" && check_image_ref "${EVENT_ENGINE_IMAGE:-raj967/sochiot-device-event-engine}:${EVENT_ENGINE_TAG:-latest}"
profile_enabled "scheduler-engine" && check_image_ref "${SCHEDULER_ENGINE_IMAGE:-raj967/sochiot-scheduler-engine}:${SCHEDULER_ENGINE_TAG:-latest}"
profile_enabled "frontend" && check_image_ref "${FRONTEND_IMAGE:-raj967/sochiot-frontend}:${FRONTEND_TAG:-latest}"

# 4. External infra connectivity advisory check
if [[ "${INFRA_MODE:-managed}" == "external" ]]; then
  log_info "INFRA_MODE=external active; ensure external PostgreSQL, MongoDB, Redis, and EMQX endpoints are reachable from Docker containers."
fi

log_info "Preflight checks completed."
