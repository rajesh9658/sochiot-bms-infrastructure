#!/usr/bin/env bash
set -euo pipefail

# Executed automatically by PostgreSQL 16 on first data-directory initialization.
# Also safe to invoke manually via scripts/deploy.sh when provisioning roles on
# an existing PostgreSQL instance.

escape_sql_literal() {
  printf '%s' "$1" | sed "s/'/''/g"
}

ensure_role_and_db() {
  local role="$1"
  local pass="$2"
  local db="$3"
  local escaped_pass
  escaped_pass="$(escape_sql_literal "$pass")"

  psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER}" --dbname postgres <<-EOSQL
    SELECT format('CREATE ROLE %I WITH LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE', '${role}', '${escaped_pass}')
    WHERE NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = '${role}') \gexec

    SELECT format('ALTER ROLE %I WITH PASSWORD %L', '${role}', '${escaped_pass}') \gexec

    SELECT format('CREATE DATABASE %I OWNER %I', '${db}', '${role}')
    WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = '${db}') \gexec

    REVOKE ALL ON DATABASE "${db}" FROM PUBLIC;
    GRANT ALL ON DATABASE "${db}" TO "${role}";
EOSQL
}

ensure_role_and_db "${BMS_DB_USER:-bms_user}" "${BMS_DB_PASSWORD:?BMS_DB_PASSWORD is required}" "${BMS_DB_NAME:-bms_db}"
ensure_role_and_db "${CONFIG_DB_USER:-config_engine}" "${CONFIG_DB_PASSWORD:?CONFIG_DB_PASSWORD is required}" "${CONFIG_DB_NAME:-config_engine}"
ensure_role_and_db "${SCHEDULER_DB_USER:-scheduler_engine}" "${SCHEDULER_DB_PASSWORD:?SCHEDULER_DB_PASSWORD is required}" "${SCHEDULER_DB_NAME:-scheduler_engine}"
