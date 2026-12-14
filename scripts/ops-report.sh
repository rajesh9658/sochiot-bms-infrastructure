#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_root_env

echo "=== Host Disk Utilization ==="
df -h "${REPO_ROOT}"

echo ""
echo "=== Container Resource Usage ==="
cids="$(dc ps -q 2>/dev/null || true)"
if [[ -n "${cids}" ]]; then
  # shellcheck disable=SC2086
  docker stats --no-stream ${cids}
else
  echo "No running containers for project ${COMPOSE_PROJECT_NAME:-default}."
fi

echo ""
echo "=== Recent Backups ==="
BACKUP_ROOT="${BACKUP_ROOT:-${REPO_ROOT}/backups/${SOCHIOT_ENV:-default}}"
if [[ -d "${BACKUP_ROOT}" ]]; then
  ls -lht "${BACKUP_ROOT}" | head -n 10
else
  echo "No backups directory at ${BACKUP_ROOT}."
fi
