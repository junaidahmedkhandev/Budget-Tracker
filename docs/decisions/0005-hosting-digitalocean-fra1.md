# 0005. Hosting: DigitalOcean Frankfurt; staging only during development

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D12, §3, §16, §19

## Context
SPEC D12 asked for managed containers and managed PostgreSQL near Pakistan, and §4.2 asks for
S3-compatible object storage. The owner wants the cheapest setup that meets the spec, to see the
monthly cost before anything is created, staging only during development, and production created in
Phase 7. The app is offline-first, so server latency barely affects users. Pakistan has no enacted
data-protection law yet; the draft bill contains localization rules for "critical personal data".

DigitalOcean facts checked on 2026-12-02:

| Service | Fact |
|---|---|
| App Platform containers | From $5/month (512 MiB) |
| App Platform dev database | $7/month (512 MB) |
| App Platform static sites | Free, up to 3 apps |
| Managed PostgreSQL | Single node from $15/month (1 GiB). PostgreSQL 18 supported. Daily backups plus WAL allow point-in-time recovery for 7 days; WAL is archived every 5 minutes. A standby node requires Advanced Edition, from $130/month |
| Spaces | $5/month for 250 GiB and 1 TiB transfer across all buckets. S3-compatible, presigned URLs, versioning (enabled through the API), available in fra1 |

## Decision
- **Region fra1.** App Platform runs the API container (with Hangfire inside), alongside Managed
  PostgreSQL 18 (single node), Spaces (one bucket per environment, versioning on), DigitalOcean
  Container Registry, and an App Platform static site for the website. DNS stays on Cloudflare.
- **Staging** is created in Phase 4 and **production** in Phase 7. Each time, the owner first approves
  the cost table in PLAN §16.6: staging about $17–25/month, production about $27–42/month on top.
- Secrets are App Platform encrypted environment variables. Each environment has its own keys,
  bucket, subdomain and Sentry/PostHog projects.
- **Recovery:** RPO ≤ 15 min (WAL every 5 min) and RTO ≤ 4 h (a point-in-time fork). There's no
  database high availability in v1.
- The stack stays portable (one container image, plain PostgreSQL, the S3 API) in case a localization
  law requires moving.

## Consequences
- The 99.5% API availability target depends on one container and one database node. That's accepted
  because the app works offline; revisit when usage or revenue justifies it.
- Data residency must be confirmed by the lawyer before launch.
- Prices are re-checked right before anything is created.
