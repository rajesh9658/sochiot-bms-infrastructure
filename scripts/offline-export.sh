#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

OUT_FILE="${1:-${REPO_ROOT}/sochiot-bms-images-$(date -u +%Y%m%d).tar.gz}"

IMAGES=(
  "raj967/sochiot-bms-backend:latest"
  "raj967/sochiot-config-engine:latest"
  "raj967/sochiot-device-event-engine:latest"
  "raj967/sochiot-scheduler-engine:latest"
  "raj967/sochiot-frontend:latest"
  "nginx:1.27.4-alpine"
  "postgres:16.8-alpine"
  "mongo:8.0.6"
  "redis:7.4.2-alpine"
  "emqx/emqx:5.8.6"
  "docker.swagger.io/swaggerapi/swagger-ui:latest"
)

PRESENT=()
for img in "${IMAGES[@]}"; do
  if docker pull "${img}"; then
    PRESENT+=("${img}")
  else
    log_warn "Skipping unavailable image: ${img}"
  fi
done

[[ "${#PRESENT[@]}" -gt 0 ]] || die "No images available to export."

log_info "Saving ${#PRESENT[@]} image(s) to ${OUT_FILE}..."
docker save "${PRESENT[@]}" | gzip > "${OUT_FILE}"
sha256sum "${OUT_FILE}" > "${OUT_FILE}.sha256"
log_info "Offline bundle created: ${OUT_FILE} (+ .sha256)"
