# 13 — Updates and Rollback

## Update & Rollback Flow

```mermaid
flowchart TD
    Cur["Running Container\n(record digest -> .deploy-state/<svc>.prev)"] --> Pull["Pull :latest\n(docker compose up -d --build <svc>)"]
    Pull --> Mig["Run one-shot migration\n(*-migrate / event-bootstrap)"]
    Mig --> Start["Recreate ONLY target container"]
    Start --> Probe{"/ready healthy?"}
    Probe -->|Yes| Done["Update Complete"]
    Probe -->|No| Check["Verify schema compatibility"]
    Check --> RB["./scripts/rollback.sh <svc>\n(uses .prev @sha256 digest + pull_policy: never)"]
```

## Everyday Commands
```bash
# Standard Docker Compose pull-and-recreate (all enabled services)
docker compose up -d --build

# Or single service
docker compose up -d --build bms-backend

# Digest-tracked update with automatic rollback state capture
./scripts/update.sh bms-backend
./scripts/update.sh config-engine

# Rollback to previous immutable digest (no :latest repull)
./scripts/rollback.sh bms-backend
```
