# Security Policy and Distribution Guidelines

## Client-Distributable Repository Rules
This repository may be shared with authorized client and on-premises deployment teams. Never commit:
- `.env` or `environments/**/.secrets/` files
- Private keys, TLS certificates (`*.pem`, `*.key`, `*.crt`), or CA keys
- Database dumps or backups (`backups/`, `*.dump`, `*.sql.gz`)
- Docker Hub tokens, GitHub tokens, or customer-specific credentials
- Application source code

## Registry Access
- Production and client deployment hosts should authenticate with a **read-only** Docker Hub access token scoped strictly to pulling images under `raj967/*`.
- Never embed owner personal passwords or read-write tokens on deployment servers.

## Secret & Runtime Isolation
- Store live secrets in `/opt/sochiot/secrets/<env>/` (`chmod 700` directory, `chmod 600` files) outside the repository working tree in production.
- Databases (`postgres`, `mongo`, `redis`) sit on an `internal: true` Docker bridge network (`sochiot_internal`) with no host port exposure.
- Internal service routes (`/api/v1/internal/`, `/internal/`, `/bootstrap/v1/`) are blocked at the Nginx gateway.
- Docker containers drop root privileges inside application images (`USER node`) and never mount `/var/run/docker.sock` or use `privileged: true`.
- Note: Any host authorized to pull Docker images can inspect compiled JavaScript artifacts inside the pulled image layers; never bake runtime secrets into Docker images.
