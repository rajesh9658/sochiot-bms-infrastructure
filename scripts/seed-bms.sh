#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

RUN_MIGRATIONS="false"
ROTATE_SERVICE_KEYS="false"

usage() {
  cat <<EOF
Usage: $0 [--with-migrations] [--rotate-service-keys]
  --with-migrations      Run bms-migrate (prisma migrate deploy) before seeding
  --rotate-service-keys  Issue fresh CONFIG_ENGINE and EVENT_ENGINE keys even if active keys exist
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-migrations)     RUN_MIGRATIONS="true"; shift ;;
    --rotate-service-keys) ROTATE_SERVICE_KEYS="true"; shift ;;
    -h|--help)             usage; exit 0 ;;
    *)                     die "Unknown argument: $1" ;;
  esac
done

load_root_env

SEED_ENV="${SECRETS_DIR}/seed.env"
[[ -f "${SEED_ENV}" ]] || die "Missing ${SEED_ENV}. Run ./scripts/init-env.sh first."

# Reject unresolved placeholders in seed.env without printing secret values
bad_seed_keys="$(awk -F= '/^[[:space:]]*#/ || /^[[:space:]]*$/ {next} $0 ~ /CHANGE_ME/ {print $1}' "${SEED_ENV}" || true)"
if [[ -n "${bad_seed_keys}" ]]; then
  die "seed.env contains unresolved CHANGE_ME placeholders in: $(echo "${bad_seed_keys}" | tr '\n' ' ')"
fi

SUPER_EMAIL="$(read_env_key "${SEED_ENV}" SUPERADMIN_EMAIL || true)"
SUPER_PASS="$(read_env_key "${SEED_ENV}" SUPERADMIN_PASSWORD || true)"
[[ -n "${SUPER_EMAIL}" && -n "${SUPER_PASS}" ]] || die "SUPERADMIN_EMAIL and SUPERADMIN_PASSWORD must be set in ${SEED_ENV}"

if [[ "${INFRA_MODE:-managed}" == "managed" ]]; then
  log_info "Ensuring PostgreSQL and Redis are running and healthy..."
  dc up -d --wait postgres redis
  dc exec -T postgres bash /docker-entrypoint-initdb.d/01-init-roles.sh
fi

if [[ "${RUN_MIGRATIONS}" == "true" ]]; then
  log_info "Running BMS Backend Prisma migrations (prisma migrate deploy)..."
  dc run --rm --no-deps bms-migrate
fi

log_info "Step 1/2: Deploying RBAC permissions catalog and 15 predefined roles..."
dc run --rm --no-deps bms-backend node dist/modules/rbac/rbac.deploy.js

log_info "Step 2/2: Seeding SuperAdmin, initial Company/Tenant/Site hierarchy, and Service API Keys from seed.env..."

NODE_SEED_SCRIPT='
const crypto = require("node:crypto");
const { prisma, disconnectPostgres } = require("/app/dist/config/prisma");
const { PasswordService } = require("/app/dist/modules/identity/application/password.service");
const { ALLOWED_SCOPES_BY_SERVICE } = require("/app/dist/modules/service-auth/service-access.policy");
const { UserRole, UserStatus, ScopeType, AccessLevel } = require("/app/dist/generated/prisma/client");

function sha256(v) {
  return crypto.createHash("sha256").update(v).digest("hex");
}

function genServiceSecret(identity) {
  const prefixMap = { CONFIG_ENGINE: "bms_cfg", EVENT_ENGINE: "bms_evt", SCHEDULER_ENGINE: "bms_sch" };
  const raw = prefixMap[identity] + "_" + crypto.randomBytes(32).toString("base64url");
  return { raw, keyPrefix: raw.slice(0, 16), hash: sha256(raw) };
}

(async () => {
  const pwdSvc = new PasswordService();
  const superEmail = (process.env.SUPERADMIN_EMAIL || "").trim().toLowerCase();
  const superPass = process.env.SUPERADMIN_PASSWORD || "";
  const superName = (process.env.SUPERADMIN_NAME || "Super Administrator").trim();

  if (!superEmail || !superPass) throw new Error("SUPERADMIN_EMAIL and SUPERADMIN_PASSWORD are required");
  if (process.env.CONFIRM_SUPERADMIN !== "true") throw new Error("CONFIRM_SUPERADMIN=true is required");

  const strength = pwdSvc.validatePasswordStrength(superPass);
  if (!strength.valid) {
    throw new Error("SUPERADMIN_PASSWORD policy check failed: " + strength.errors.join("; "));
  }

  const companyCode = (process.env.SEED_COMPANY_CODE || "SOCHIOT_HQ").trim();
  const companyName = (process.env.SEED_COMPANY_NAME || "SochIoT Headquarters").trim();
  const companyEmail = (process.env.SEED_COMPANY_EMAIL || superEmail).trim();

  const company = await prisma.company.upsert({
    where: { code: companyCode },
    update: { name: companyName, status: "ACTIVE", deletedAt: null },
    create: { code: companyCode, name: companyName, email: companyEmail, status: "ACTIVE" },
  });

  const tenantName = (process.env.SEED_TENANT_NAME || "Default Tenant").trim();
  const tenantEmail = (process.env.SEED_TENANT_EMAIL || companyEmail).trim();
  let tenant = await prisma.tenant.findFirst({ where: { name: tenantName, deletedAt: null } });
  if (!tenant) {
    tenant = await prisma.tenant.create({
      data: {
        companyId: company.id,
        name: tenantName,
        email: tenantEmail,
        subscription: "PREMIUM",
        subscriptionPeriod: "YEARLY",
        status: "ACTIVE",
      },
    });
  }

  const zoneName = (process.env.SEED_ZONE_NAME || "Default Zone").trim();
  const zone = await prisma.zone.upsert({
    where: { tenantId_name: { tenantId: tenant.id, name: zoneName } },
    update: { status: "ACTIVE", deletedAt: null },
    create: { tenantId: tenant.id, name: zoneName, status: "ACTIVE" },
  });

  const areaName = (process.env.SEED_TENANT_AREA_NAME || "Default Area").trim();
  const tenantArea = await prisma.tenantArea.upsert({
    where: { zoneId_name: { zoneId: zone.id, name: areaName } },
    update: { status: "ACTIVE", deletedAt: null },
    create: { tenantId: tenant.id, zoneId: zone.id, name: areaName, status: "ACTIVE" },
  });

  const siteName = (process.env.SEED_SITE_NAME || "Primary Site").trim();
  let site = await prisma.site.findFirst({ where: { tenantId: tenant.id, name: siteName } });
  if (!site) {
    site = await prisma.site.create({
      data: {
        tenantId: tenant.id,
        zoneId: zone.id,
        areaId: tenantArea.id,
        name: siteName,
        isActive: true,
      },
    });
  }

  const superRole = await prisma.role.findFirst({
    where: { name: "SUPER_ADMIN", tenantId: null, isDeleted: false },
  });
  const superHash = await pwdSvc.hash(superPass);

  const superAdmin = await prisma.user.upsert({
    where: { email: superEmail },
    update: {
      name: superName,
      companyId: company.id,
      tenantId: tenant.id,
      role: UserRole.SUPER_ADMIN,
      roleId: superRole ? superRole.id : undefined,
      scopeType: ScopeType.TENANT,
      scopeId: tenant.id,
      access: AccessLevel.BOTH,
      status: UserStatus.ACTIVE,
      passwordHash: superHash,
      deletedAt: null,
    },
    create: {
      name: superName,
      email: superEmail,
      companyId: company.id,
      tenantId: tenant.id,
      role: UserRole.SUPER_ADMIN,
      roleId: superRole ? superRole.id : undefined,
      scopeType: ScopeType.TENANT,
      scopeId: tenant.id,
      access: AccessLevel.BOTH,
      status: UserStatus.ACTIVE,
      passwordHash: superHash,
      features: { dashboard: true, reports: true, alarm: true, ackAlarm: true, ticket: true, serviceHistory: true, dpr: true },
    },
  });

  const optionalAccounts = [
    { role: UserRole.ADMIN,    roleName: "ADMIN",    email: process.env.SEED_ADMIN_EMAIL,    pass: process.env.SEED_ADMIN_PASSWORD,    name: "Admin User" },
    { role: UserRole.MANAGER,  roleName: "MANAGER",  email: process.env.SEED_MANAGER_EMAIL,  pass: process.env.SEED_MANAGER_PASSWORD,  name: "Manager User" },
    { role: UserRole.OPERATOR, roleName: "OPERATOR", email: process.env.SEED_OPERATOR_EMAIL, pass: process.env.SEED_OPERATOR_PASSWORD, name: "Operator User" },
    { role: UserRole.VIEWER,   roleName: "VIEWER",   email: process.env.SEED_VIEWER_EMAIL,   pass: process.env.SEED_VIEWER_PASSWORD,   name: "Viewer User" },
  ];

  const createdUsers = [];
  for (const acc of optionalAccounts) {
    const em = (acc.email || "").trim().toLowerCase();
    const pw = acc.pass || "";
    if (!em || !pw) continue;
    const roleRow = await prisma.role.findFirst({ where: { name: acc.roleName, tenantId: null, isDeleted: false } });
    const h = await pwdSvc.hash(pw);
    await prisma.user.upsert({
      where: { email: em },
      update: { status: UserStatus.ACTIVE, deletedAt: null },
      create: {
        name: acc.name,
        email: em,
        companyId: company.id,
        tenantId: tenant.id,
        role: acc.role,
        roleId: roleRow ? roleRow.id : undefined,
        scopeType: ScopeType.SITE,
        scopeId: String(site.id),
        access: AccessLevel.BOTH,
        status: UserStatus.ACTIVE,
        passwordHash: h,
      },
    });
    createdUsers.push(acc.roleName);
  }

  const issuedKeys = {};
  if (process.env.SEED_ISSUE_SERVICE_KEYS === "true") {
    const rotate = process.env.ROTATE_SERVICE_KEYS === "true";
    for (const identity of ["CONFIG_ENGINE", "EVENT_ENGINE", "SCHEDULER_ENGINE"]) {
      const existing = await prisma.apiKey.findFirst({
        where: { tenantId: tenant.id, serviceIdentity: identity, isActive: true, revokedAt: null },
      });
      if (!existing || rotate) {
        if (existing && rotate) {
          await prisma.apiKey.update({
            where: { id: existing.id },
            data: { isActive: false, revokedAt: new Date(), revokeReason: "Rotated by seed-bms.sh" },
          });
        }
        const { raw, keyPrefix, hash } = genServiceSecret(identity);
        await prisma.apiKey.create({
          data: {
            userId: superAdmin.id,
            name: identity + " (Bootstrap)",
            key: keyPrefix,
            hash,
            serviceIdentity: identity,
            tenantId: tenant.id,
            siteIds: [],
            allTenantSites: true,
            permissions: [...ALLOWED_SCOPES_BY_SERVICE[identity]],
            isActive: true,
          },
        });
        issuedKeys[identity] = raw;
      }
    }
  }

  const summary = {
    event: "bms.seed.completed",
    companyId: company.id,
    tenantId: tenant.id,
    siteId: site.id,
    superAdminEmail: superAdmin.email,
    optionalUsers: createdUsers,
    issuedServiceKeys: Object.keys(issuedKeys),
  };
  if (issuedKeys.CONFIG_ENGINE) {
    process.stdout.write("\n__SET_ENV__:config-engine.env:BMS_SERVICE_TOKEN=" + issuedKeys.CONFIG_ENGINE);
    process.stdout.write("\n__SET_ENV__:bms-backend.env:CONFIG_ENGINE_API_KEY=" + issuedKeys.CONFIG_ENGINE);
    process.stdout.write("\n__SET_ENV__:scheduler-engine.env:CONFIG_ENGINE_SERVICE_TOKEN=" + issuedKeys.CONFIG_ENGINE);
  }
  if (issuedKeys.EVENT_ENGINE) {
    process.stdout.write("\n__SET_ENV__:event-engine.env:BMS_SERVICE_TOKEN=" + issuedKeys.EVENT_ENGINE);
    process.stdout.write("\n__SET_ENV__:event-engine.env:CONFIG_ENGINE_SERVICE_TOKEN=" + issuedKeys.EVENT_ENGINE);
    process.stdout.write("\n__SET_ENV__:bms-backend.env:EVENT_ENGINE_API_KEY=" + issuedKeys.EVENT_ENGINE);
  }
  if (issuedKeys.SCHEDULER_ENGINE) {
    process.stdout.write("\n__SET_ENV__:scheduler-engine.env:BMS_SERVICE_TOKEN=" + issuedKeys.SCHEDULER_ENGINE);
  }
  process.stdout.write("\n__SEED_SUMMARY__:" + JSON.stringify(summary) + "\n");
})().then(async () => {
  await disconnectPostgres();
  process.exit(0);
}).catch(async (err) => {
  console.error(err && err.message ? err.message : err);
  await disconnectPostgres().catch(() => {});
  process.exit(1);
});
'

while IFS= read -r raw_line || [[ -n "${raw_line}" ]]; do
  raw_line="${raw_line%$'\r'}"
  [[ -z "${raw_line}" || "${raw_line}" =~ ^[[:space:]]*# ]] && continue
  [[ "${raw_line}" == *=* ]] || continue
  k="${raw_line%%=*}"
  v="${raw_line#*=}"
  k="${k//[[:space:]]/}"
  export "${k}=${v}"
done < "${SEED_ENV}"

SEED_RESULT="$(
  dc run --rm --no-deps \
    -e SUPERADMIN_NAME \
    -e SUPERADMIN_EMAIL \
    -e SUPERADMIN_PASSWORD \
    -e CONFIRM_SUPERADMIN \
    -e SEED_COMPANY_NAME \
    -e SEED_COMPANY_CODE \
    -e SEED_COMPANY_EMAIL \
    -e SEED_TENANT_NAME \
    -e SEED_TENANT_EMAIL \
    -e SEED_ZONE_NAME \
    -e SEED_TENANT_AREA_NAME \
    -e SEED_SITE_NAME \
    -e SEED_ISSUE_SERVICE_KEYS \
    -e SEED_ADMIN_EMAIL \
    -e SEED_ADMIN_PASSWORD \
    -e SEED_MANAGER_EMAIL \
    -e SEED_MANAGER_PASSWORD \
    -e SEED_OPERATOR_EMAIL \
    -e SEED_OPERATOR_PASSWORD \
    -e SEED_VIEWER_EMAIL \
    -e SEED_VIEWER_PASSWORD \
    -e ROTATE_SERVICE_KEYS="${ROTATE_SERVICE_KEYS}" \
    bms-backend node -e "${NODE_SEED_SCRIPT}"
)"

# Apply any newly issued service keys directly into secrets env files using pure POSIX/Bash (no host Node.js required)
update_env_kv() {
  local file="$1"
  local key="$2"
  local val="$3"
  [[ -f "${file}" ]] || return 0
  local tmp
  tmp="$(mktemp)"
  awk -v k="${key}" -v v="${val}" '
    BEGIN { done=0 }
    $0 ~ ("^" k "=") { print k "=" v; done=1; next }
    { print }
    END { if (!done) print k "=" v }
  ' "${file}" > "${tmp}"
  mv "${tmp}" "${file}"
  chmod 600 "${file}"
}

while IFS= read -r line; do
  if [[ "${line}" == __SET_ENV__:* ]]; then
    payload="${line#__SET_ENV__:}"
    target_file="${payload%%:*}"
    kv="${payload#*:}"
    k="${kv%%=*}"
    v="${kv#*=}"
    update_env_kv "${SECRETS_DIR}/${target_file}" "${k}" "${v}"
  elif [[ "${line}" == __SEED_SUMMARY__:* ]]; then
    printf '%s\n' "${line#__SEED_SUMMARY__:}"
  fi
done <<< "${SEED_RESULT}"

log_info "Initial seeding completed successfully."
