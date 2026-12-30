#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

TARGET="${1:-all}"
load_root_env

"${SCRIPT_DIR}/validate-env.sh"

mkdir -p "${REPO_ROOT}/.deploy-state"

record_digest() {
  local svc="$1"
  local cid img digest
  cid="$(dc ps -q "${svc}" 2>/dev/null || true)"
  [[ -n "${cid}" ]] || return 0
  img="$(docker inspect --format '{{.Image}}' "${cid}" 2>/dev/null || true)"
  digest="$(docker image inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}}{{end}}' "${img}" 2>/dev/null || true)"
  if [[ -n "${digest}" ]]; then
    printf '%s\n' "${digest}" > "${REPO_ROOT}/.deploy-state/${svc}.current"
  fi
}

ensure_managed_infra() {
  [[ "${INFRA_MODE:-managed}" == "managed" ]] || return 0
  log_info "Starting shared stateful infrastructure (postgres, mongo, redis, emqx)..."
  dc up -d --wait postgres mongo redis emqx
  # Ensure roles exist even if Postgres volume was initialized earlier
  dc exec -T postgres bash /docker-entrypoint-initdb.d/01-init-roles.sh
  log_info "Shared infrastructure is healthy."
}

deploy_bms_backend() {
  log_info "Deploying Priority 1: bms-backend (migrate -> start -> ready)..."
  if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
    dc pull bms-backend
  fi
  dc run --rm --no-deps bms-migrate
  dc up -d --no-deps --no-build bms-backend
  wait_service_healthy "bms-backend"
  record_digest "bms-backend"
}

deploy_config_engine() {
  log_info "Deploying Priority 2: config-engine (migrate -> api + worker -> ready)..."
  if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
    dc pull config-api
  fi
  dc run --rm --no-deps config-migrate
  dc up -d --no-deps --no-build config-api config-worker
  wait_service_healthy "config-api"
  wait_service_healthy "config-worker"
  record_digest "config-api"
  record_digest "config-worker"

  if dc ps -q bms-backend >/dev/null 2>&1 && [[ -n "$(dc ps -q bms-backend)" ]]; then
    log_info "Verifying internal HTTP connectivity from config-api to bms-backend..."
    dc exec -T config-api node -e "fetch('http://bms-backend:3001/health').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"
    log_info "Verified config-api -> bms-backend HTTP connectivity."
  fi
}

deploy_event_engine() {
  log_info "Deploying Priority 3: event-engine (mongo bootstrap -> api + worker + batch-writer -> ready)..."
  if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
    dc pull event-api
  fi
  dc run --rm --no-deps event-bootstrap
  dc up -d --no-deps --no-build event-api event-worker event-batch-writer
  wait_service_healthy "event-api"
  wait_service_healthy "event-worker"
  wait_service_healthy "event-batch-writer"
  record_digest "event-api"
  record_digest "event-worker"
  record_digest "event-batch-writer"
}

deploy_scheduler_engine() {
  log_info "Deploying Priority 4: scheduler-engine (migrate -> api + worker -> ready)..."
  if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
    dc pull scheduler-api
  fi
  dc run --rm --no-deps scheduler-migrate
  dc up -d --no-deps --no-build scheduler-api scheduler-worker
  wait_service_healthy "scheduler-api"
  wait_service_healthy "scheduler-worker"
  record_digest "scheduler-api"
  record_digest "scheduler-worker"
}

deploy_frontend() {
  log_info "Deploying Priority 5: frontend..."
  if [[ "${APP_PULL_POLICY:-always}" != "never" ]]; then
    dc pull frontend
  fi
  dc up -d --no-deps --no-build frontend
  wait_service_healthy "frontend"
  record_digest "frontend"
}

deploy_gateway() {
  if profile_enabled "swagger"; then
    log_info "Deploying Swagger UI..."
    dc up -d --no-deps --no-build swagger-auth swagger-ui
    wait_service_healthy "swagger-auth"
    wait_service_healthy "swagger-ui"
  fi
  profile_enabled "gateway" || return 0
  log_info "Deploying Nginx API gateway..."
  dc up -d --no-deps --no-build nginx
  wait_service_healthy "nginx"
}

ensure_managed_infra

case "${TARGET}" in
  bms-backend)
    deploy_bms_backend
    deploy_gateway
    ;;
  config-engine)
    deploy_config_engine
    deploy_gateway
    ;;
  event-engine)
    deploy_event_engine
    deploy_gateway
    ;;
  scheduler-engine)
    deploy_scheduler_engine
    deploy_gateway
    ;;
  frontend)
    deploy_frontend
    deploy_gateway
    ;;
  gateway|nginx)
    deploy_gateway
    ;;
  all)
    profile_enabled "bms-backend" && deploy_bms_backend
    profile_enabled "config-engine" && deploy_config_engine
    profile_enabled "event-engine" && deploy_event_engine
    profile_enabled "scheduler-engine" && deploy_scheduler_engine
    profile_enabled "frontend" && deploy_frontend
    deploy_gateway
    ;;
  *)
    die "Usage: $0 <bms-backend|config-engine|event-engine|scheduler-engine|frontend|gateway|all>"
    ;;
esac

log_info "Deployment of '${TARGET}' completed successfully."
