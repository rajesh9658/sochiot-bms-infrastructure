# 03 — First installation

1. Check the [host prerequisites](02-prerequisites.md). Clone the repository and run `docker login` as shown in the [installation walkthrough](../README.md#quick-installation).
2. Choose one deployment guide for the checkout. Setup preserves the root `.env` and existing service files, so use a separate checkout for each environment.
   - [Staging](04-staging-deployment.md) uses the full profile for testing.
   - [Production](05-production-deployment.md) uses a dedicated secrets directory and public TLS certificates.
   - [On-premises](06-client-onprem-deployment.md) covers managed and external infrastructure.
3. Review the [environment files](07-environment-variables.md) and configure the initial administrator in `seed.env`.
4. Run the [migration and seed step](21-fresh-migration-and-seeding.md) once for the fresh database. This supplies the service keys required by preflight.
5. Follow the selected guide through preflight, deployment and health checks.
