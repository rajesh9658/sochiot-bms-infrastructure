#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

TARGET="${1:-}"
SKIP_CONFIRM="${2:-}"
[[ -n "${TARGET}" ]] || die "Usage: $0 <bms-backend|config-engine|event-engine|scheduler-engine|service-name> [--yes]"

load_root_env
services_list="$(expand_runtime_services "${TARGET}")"

log_warn "ROLLBACK NOTICE: Database migrations applied by newer releases are NOT automatically reverted."
log_warn "Confirm the previous image is backward-compatible with the current database schema."

if [[ "${SKIP_CONFIRM}" != "--yes" ]]; then
  read -r -p "Proceed with rollback for [${services_list}]? (yes/no): " ans
  [[ "${ans}" == "yes" ]] || die "Rollback aborted by operator."
fi

for svc in ${services_list}; do
  prev_file="${REPO_ROOT}/.deploy-state/${svc}.prev"
  [[ -f "${prev_file}" ]] || die "No previous image digest recorded at ${prev_file}"
  prev_ref="$(cat "${prev_file}")"
  [[ -n "${prev_ref}" ]] || die "Empty digest in ${prev_file}"

  override_file="${REPO_ROOT}/.deploy-state/rollback-${svc}.yml"
  cat > "${override_file}" <<EOF
services:
  ${svc}:
    image: ${prev_ref}
    pull_policy: if_not_present
EOF

  log_info "Rolling back '${svc}' to recorded reference (without pulling :latest)..."
  (
    cd "${REPO_ROOT}"
    IFS=':' read -ra base_files <<< "${COMPOSE_FILE:-docker-compose.yml}"
    args=()
    for f in "${base_files[@]}"; do
      args+=(-f "${f}")
    done
    args+=(-f "${override_file}")
    APP_PULL_POLICY=never docker compose "${args[@]}" up -d --no-deps --no-build --pull never "${svc}"
  )

  wait_service_healthy "${svc}"
  rm -f "${override_file}"
  log_info "Rollback succeeded for '${svc}'."
done
