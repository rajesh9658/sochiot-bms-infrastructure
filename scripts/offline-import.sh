#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

BUNDLE="${1:-}"
[[ -n "${BUNDLE}" && -f "${BUNDLE}" ]] || die "Usage: $0 <sochiot-bms-images.tar.gz>"

if [[ -f "${BUNDLE}.sha256" ]]; then
  log_info "Verifying bundle checksum..."
  sha256sum -c "${BUNDLE}.sha256"
fi

log_info "Loading Docker images from ${BUNDLE}..."
gunzip -c "${BUNDLE}" | docker load
log_info "Offline image import complete. Ensure docker-compose.offline.yml is active in .env (./scripts/setup.sh onprem --offline)."
