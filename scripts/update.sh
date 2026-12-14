#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

TARGET="${1:-}"
[[ -n "${TARGET}" ]] || die "Usage: $0 <bms-backend|config-engine|event-engine|scheduler-engine|gateway|all>"

load_root_env
mkdir -p "${REPO_ROOT}/.deploy-state"

save_previous_digest() {
  local svc="$1"
  local cid img digest
  cid="$(dc ps -q "${svc}" 2>/dev/null || true)"
  [[ -n "${cid}" ]] || return 0
  img="$(docker inspect --format '{{.Image}}' "${cid}" 2>/dev/null || true)"
  digest="$(docker image inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}}{{end}}' "${img}" 2>/dev/null || true)"
  if [[ -n "${digest}" ]]; then
    printf '%s\n' "${digest}" > "${REPO_ROOT}/.deploy-state/${svc}.prev"
    log_info "Recorded previous digest for '${svc}' in .deploy-state/${svc}.prev"
  fi
}

services_list="$(expand_runtime_services "${TARGET}")"
[[ -n "${services_list}" ]] || die "No active services matched '${TARGET}' under COMPOSE_PROFILES=${COMPOSE_PROFILES:-}"

for svc in ${services_list}; do
  save_previous_digest "${svc}"
done

if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
  log_info "Pulling latest images for: ${services_list}"
  # shellcheck disable=SC2086
  dc pull ${services_list}
fi

# Run required pre-start migrations only for the updated group(s)
case "${TARGET}" in
  bms-backend)      dc run --rm --no-deps bms-migrate ;;
  config-engine)    dc run --rm --no-deps config-migrate ;;
  event-engine)     dc run --rm --no-deps event-bootstrap ;;
  scheduler-engine) dc run --rm --no-deps scheduler-migrate ;;
  all)
    profile_enabled "bms-backend" && dc run --rm --no-deps bms-migrate
    profile_enabled "config-engine" && dc run --rm --no-deps config-migrate
    profile_enabled "event-engine" && dc run --rm --no-deps event-bootstrap
    profile_enabled "scheduler-engine" && dc run --rm --no-deps scheduler-migrate
    ;;
  *) ;;
esac

log_info "Recreating only affected service(s): ${services_list}"
# shellcheck disable=SC2086
dc up -d --no-deps --no-build ${services_list}

for svc in ${services_list}; do
  if ! wait_service_healthy "${svc}"; then
    die "Update health check failed for '${svc}'. To roll back, verify schema compatibility and run: ./scripts/rollback.sh ${svc}"
  fi
done

log_info "Update completed successfully for: ${services_list}"
