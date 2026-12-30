#!/usr/bin/env bash
set -euo pipefail

COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${COMMON_DIR}/../.." && pwd)"
export MSYS_NO_PATHCONV=1

log_info()  { printf '[INFO]  %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
log_warn()  { printf '[WARN]  %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }
log_error() { printf '[ERROR] %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }
die()       { log_error "$*"; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

load_root_env() {
  local env_file="${REPO_ROOT}/.env"
  [[ -f "${env_file}" ]] || die "Root .env not found at ${env_file}. Run ./scripts/setup.sh <staging|production|onprem> first."
  local caller_profiles="${COMPOSE_PROFILES:-}"
  set -a
  # shellcheck disable=SC1090
  source "${env_file}"
  set +a
  if [[ -n "${caller_profiles}" ]]; then
    COMPOSE_PROFILES="${caller_profiles}"
    export COMPOSE_PROFILES
  fi
  SECRETS_DIR_RAW="${SECRETS_DIR:-}"
  CERTS_DIR_RAW="${CERTS_DIR:-}"
  if [[ -n "${SECRETS_DIR:-}" && "${SECRETS_DIR}" == ./* ]]; then
    SECRETS_DIR="${REPO_ROOT}/${SECRETS_DIR#./}"
  fi
  if [[ -n "${CERTS_DIR:-}" && "${CERTS_DIR}" == ./* ]]; then
    CERTS_DIR="${REPO_ROOT}/${CERTS_DIR#./}"
  fi
}

dc() {
  (
    cd "${REPO_ROOT}"
    SECRETS_DIR="${SECRETS_DIR_RAW:-${SECRETS_DIR:-}}" \
    CERTS_DIR="${CERTS_DIR_RAW:-${CERTS_DIR:-}}" \
    docker compose "$@"
  )
}

# Read a single key from a dotenv file without exporting or echoing it.
read_env_key() {
  local file="$1"
  local key="$2"
  [[ -f "${file}" ]] || return 1
  awk -F= -v k="${key}" '
    $0 ~ /^[[:space:]]*#/ { next }
    $1 == k {
      sub(/^[^=]*=/, "", $0)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
      print $0
      found=1
      exit
    }
    END { if (!found) exit 1 }
  ' "${file}"
}

sha256_str() {
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$1" | sha256sum | awk '{print $1}'
  else
    printf '%s' "$1" | openssl dgst -sha256 -r | awk '{print $1}'
  fi
}

profile_enabled() {
  local target="$1"
  local profiles="${COMPOSE_PROFILES:-}"
  [[ ",${profiles}," == *",${target},"* ]] || [[ ",${profiles}," == *",full,"* ]] || {
    [[ ",${profiles}," == *",core,"* ]] && [[ "${target}" == "bms-backend" || "${target}" == "config-engine" || "${target}" == "frontend" || "${target}" == "gateway" ]]
  }
}

expand_runtime_services() {
  local target="$1"
  case "${target}" in
    bms-backend)      echo "bms-backend" ;;
    config-engine)    echo "config-api config-worker" ;;
    event-engine)     echo "event-api event-worker event-batch-writer" ;;
    scheduler-engine) echo "scheduler-api scheduler-worker" ;;
    frontend)         echo "frontend" ;;
    swagger) echo "swagger-auth swagger-ui" ;;
    swagger-auth|swagger-ui) echo "${target}" ;;
    gateway|nginx)    echo "nginx" ;;
    config-api|config-worker|event-api|event-worker|event-batch-writer|scheduler-api|scheduler-worker|swagger-ui)
      echo "${target}"
      ;;
    all)
      local out=()
      profile_enabled "bms-backend" && out+=("bms-backend")
      profile_enabled "config-engine" && out+=("config-api" "config-worker")
      profile_enabled "event-engine" && out+=("event-api" "event-worker" "event-batch-writer")
      profile_enabled "scheduler-engine" && out+=("scheduler-api" "scheduler-worker")
      profile_enabled "frontend" && out+=("frontend")
      profile_enabled "swagger" && out+=("swagger-auth" "swagger-ui")
      profile_enabled "gateway" && out+=("nginx")
      echo "${out[*]}"
      ;;
    *)
      die "Unknown service or group: ${target}"
      ;;
  esac
}

wait_service_healthy() {
  local svc="$1"
  local max_attempts="${2:-36}"
  local sleep_sec="${3:-5}"
  local cid status i

  for ((i=1; i<=max_attempts; i++)); do
    cid="$(dc ps -q "${svc}" 2>/dev/null || true)"
    if [[ -n "${cid}" ]]; then
      status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "${cid}" 2>/dev/null || echo "unknown")"
      if [[ "${status}" == "healthy" || "${status}" == "running" ]]; then
        log_info "Service '${svc}' is ${status}."
        return 0
      fi
      if [[ "${status}" == "exited" || "${status}" == "dead" ]]; then
        log_error "Service '${svc}' exited unexpectedly (status=${status})."
        dc logs --tail 40 "${svc}" || true
        return 1
      fi
    fi
    sleep "${sleep_sec}"
  done

  log_error "Timed out waiting for '${svc}' to become healthy."
  dc logs --tail 40 "${svc}" || true
  return 1
}

is_ipv4() {
  [[ "${1:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

# Detect primary outbound non-loopback LAN IPv4 across Linux, macOS, and Windows Git Bash.
detect_host_ip() {
  local ip=""
  if command -v ip >/dev/null 2>&1; then
    ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}' || true)"
  fi
  if [[ -z "${ip}" ]] && command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i !~ /^127\./ && $i ~ /^[0-9]+\./) {print $i; exit}}' || true)"
  fi
  if [[ -z "${ip}" ]] && command -v route >/dev/null 2>&1; then
    # Windows route print -4 0.0.0.0
    ip="$(route print -4 0.0.0.0 2>/dev/null | awk '$1=="0.0.0.0" && $2=="0.0.0.0" {print $4; exit}' | tr -d '\r' || true)"
    # macOS fallback (route -n get default)
    if [[ -z "${ip}" ]] && command -v ipconfig >/dev/null 2>&1; then
      local iface
      iface="$(route -n get default 2>/dev/null | awk '/interface:/{print $2; exit}' || true)"
      [[ -n "${iface}" ]] && ip="$(ipconfig getifaddr "${iface}" 2>/dev/null || true)"
    fi
  fi
  if is_ipv4 "${ip}" && [[ "${ip}" != 127.* && "${ip}" != "0.0.0.0" ]]; then
    echo "${ip}"
  fi
}
