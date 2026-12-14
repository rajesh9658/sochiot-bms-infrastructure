# 02 — Prerequisites

## Host Requirements (Ubuntu 22.04 / 24.04 LTS)
- **CPU / RAM**: Minimum 4 vCPU / 8 GB RAM for core stack (`bms-backend` + `config-engine` + managed databases); 8 vCPU / 16 GB RAM recommended for full stack (`+ event-engine + scheduler-engine`).
- **Disk**: Minimum 20 GB free (`/var/lib/docker` + backups/logs); SSD recommended for PostgreSQL & MongoDB.
- **Software**:
  - `docker` Engine (`>= 24.0`)
  - `docker compose` v2 plugin (`>= 2.20.0`, required for `pull_policy` and `profiles`)
  - `openssl`, `bash`, `curl`, `git`
- **Network / Firewall**:
  - Inbound HTTP/HTTPS (`80`/`443` or `8080`/`8443`) to `nginx`
  - Inbound MQTTS (`8883`) to `emqx` from gateway subnets
  - Outbound HTTPS to `registry-1.docker.io` / `auth.docker.io` (unless using offline bundle)
- **Registry Credentials**: Read-only Docker Hub account/PAT with pull access to `raj967/*`.
