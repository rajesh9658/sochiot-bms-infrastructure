#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
load_root_env
require_cmd openssl

credentials="${SECRETS_DIR:?}/swagger.env"
auth_dir="${SECRETS_DIR}/nginx-auth"
umask 077
if [[ ! -f "$credentials" ]]; then
  password="$(openssl rand -hex 20)"
  printf 'SWAGGER_USERNAME=swagger\nSWAGGER_PASSWORD=%s\n' "$password" > "$credentials"
fi
username="$(read_env_key "$credentials" SWAGGER_USERNAME || true)"
password="$(read_env_key "$credentials" SWAGGER_PASSWORD || true)"
[[ "$username" =~ ^[a-zA-Z0-9_.-]+$ && -n "$password" ]] || die "Check SWAGGER_USERNAME and SWAGGER_PASSWORD in $credentials"

mkdir -p "$auth_dir"
chmod 755 "$auth_dir"
hash="$(printf '%s\n' "$password" | openssl passwd -6 -stdin)"
tmp="$(mktemp "$auth_dir/.swagger.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
printf '%s:%s\n' "$username" "$hash" > "$tmp"
chmod 644 "$tmp"
mv "$tmp" "$auth_dir/swagger.htpasswd"
log_info "Swagger credentials configured from $credentials"
