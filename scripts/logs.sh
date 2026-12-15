#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

SERVICE="${1:-}"
TAIL="${2:-200}"
FOLLOW="${3:-}"

load_root_env

if [[ -z "${SERVICE}" ]]; then
  dc logs --tail "${TAIL}"
  exit 0
fi

if [[ "${FOLLOW}" == "-f" || "${FOLLOW}" == "--follow" ]]; then
  dc logs -f --tail "${TAIL}" "${SERVICE}"
else
  dc logs --tail "${TAIL}" "${SERVICE}"
fi
