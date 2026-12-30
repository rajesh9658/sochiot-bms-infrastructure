#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_root_env

echo "================================================================="
echo " SochIoT BMS Infrastructure Health Summary (env=${SOCHIOT_ENV:-unknown})"
echo "================================================================="

dc ps --format "table {{.Service}}\t{{.State}}\t{{.Status}}"

probe_http() {
  local svc="$1"
  local url="$2"
  local cid
  cid="$(dc ps -q "${svc}" 2>/dev/null || true)"
  [[ -n "${cid}" ]] || return 0
  if dc exec -T "${svc}" node -e "fetch('${url}').then(r=>{console.log(r.status);process.exit(r.ok?0:1)}).catch(()=>process.exit(1))" >/dev/null 2>&1; then
    log_info "READY   ${svc} -> ${url}"
  else
    log_error "UNREADY ${svc} -> ${url}"
    return 1
  fi
}

FAIL=0

if [[ "${INFRA_MODE:-managed}" == "managed" ]]; then
  dc exec -T postgres pg_isready -U "$(read_env_key "${SECRETS_DIR}/infra.env" POSTGRES_USER)" >/dev/null 2>&1 \
    && log_info "HEALTHY postgres" || { log_error "UNHEALTHY postgres"; FAIL=1; }
  dc exec -T mongo mongosh --quiet --eval "db.adminCommand('ping').ok" >/dev/null 2>&1 \
    && log_info "HEALTHY mongo" || { log_error "UNHEALTHY mongo"; FAIL=1; }
  dc exec -T redis sh -c 'REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli ping' 2>/dev/null | grep -q PONG \
    && log_info "HEALTHY redis" || { log_error "UNHEALTHY redis"; FAIL=1; }
  dc exec -T emqx emqx ctl status >/dev/null 2>&1 \
    && log_info "HEALTHY emqx" || { log_error "UNHEALTHY emqx"; FAIL=1; }
fi

probe_http "bms-backend"       "http://127.0.0.1:3001/ready" || FAIL=1
probe_http "config-api"        "http://127.0.0.1:3101/api/config/v1/ready" || FAIL=1
probe_http "config-worker"     "http://127.0.0.1:3102/ready" || FAIL=1
probe_http "event-api"         "http://127.0.0.1:3201/api/events/v1/ready" || FAIL=1
probe_http "event-worker"      "http://127.0.0.1:3202/ready" || FAIL=1
probe_http "event-batch-writer" "http://127.0.0.1:3203/ready" || FAIL=1
probe_http "scheduler-api"     "http://127.0.0.1:3301/api/scheduler/v1/ready" || FAIL=1
probe_http "scheduler-worker"  "http://127.0.0.1:3302/ready" || FAIL=1

if profile_enabled "frontend"; then
  if dc exec -T frontend wget -qO- http://127.0.0.1/healthz >/dev/null 2>&1; then
    log_info "READY   frontend -> /"
  else
    log_error "UNREADY frontend"
    FAIL=1
  fi
fi

if profile_enabled "swagger"; then
  if dc exec -T swagger-auth wget -qO- http://127.0.0.1:8081/login >/dev/null 2>&1; then
    log_info "READY   swagger-auth"
  else
    log_error "UNREADY swagger-auth"
    FAIL=1
  fi
  if dc exec -T swagger-ui wget -qO- http://127.0.0.1:8080/ >/dev/null 2>&1; then
    log_info "READY   swagger-ui -> /swagger/"
  else
    log_error "UNREADY swagger-ui"
    FAIL=1
  fi
fi

if profile_enabled "gateway"; then
  if dc exec -T nginx wget -qO- http://127.0.0.1:8080/nginx-health >/dev/null 2>&1; then
    log_info "READY   nginx -> http://127.0.0.1:8080/nginx-health"
  else
    log_error "UNREADY nginx"
    FAIL=1
  fi
fi

echo "--- Running Image Digests ---"
for cid in $(dc ps -q 2>/dev/null || true); do
  name="$(docker inspect --format '{{index .Config.Labels "com.docker.compose.service"}}' "${cid}")"
  img_id="$(docker inspect --format '{{.Image}}' "${cid}")"
  repo_digest="$(docker image inspect --format '{{if .RepoDigests}}{{index .RepoDigests 0}}{{else}}{{.Id}}{{end}}' "${img_id}" 2>/dev/null || echo "${img_id}")"
  printf '%-20s %s\n' "${name}" "${repo_digest}"
done

exit "${FAIL}"
