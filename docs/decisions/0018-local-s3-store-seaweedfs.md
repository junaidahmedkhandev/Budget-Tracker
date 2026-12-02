# 0018. Local S3-compatible store: SeaweedFS instead of MinIO

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: SPEC §16 (local environment), CLAUDE.md Commands

## Context
SPEC §16 lists the local stack as API, PostgreSQL, **MinIO** and Mailpit. Checked on 2026-12-02:
- The `minio/minio` GitHub repository is **archived** (last push 2026-04-24).
- The `minio/minio` repository on Docker Hub returns **404**.

An unmaintained server whose images have been removed can't be the base for local development or
Testcontainers. Production isn't affected: it uses DigitalOcean Spaces (ADR-0005). Local development
needs an S3-compatible store that supports SigV4 presigned PUT and GET URLs, so the attachment flow
can be tested exactly as in production.

Options:

| Option | Status on 2026-12-02 | Notes |
|---|---|---|
| **SeaweedFS** | Apache-2.0, maintained since 2015, images published weekly | S3 gateway with SigV4 and presigned URLs; one container (`weed server -s3`); needs a small credentials config file |
| RustFS | Apache-2.0, 1.0.7, very active (about 37k GitHub stars) | Built as a MinIO drop-in; young |
| Adobe S3Mock | Apache-2.0, 5.2.3 | Designed for tests; less like a real server |
| Old MinIO image | — | Unmaintained, AGPL, could disappear |

## Decision
- Use **SeaweedFS** in `infra/docker-compose.yml`, and as a generic Testcontainers container in the
  integration tests, pinned to an exact image tag in Phase 1.
- Keep RustFS as the fallback if SeaweedFS's presigned-URL behavior differs from Spaces in a way that
  matters.
- `Testcontainers.Minio` isn't used.

## Consequences
- SPEC §16 names SeaweedFS for local development, and the Commands section of CLAUDE.md lists it as a
  local service.
- Phase 1 pins the image tag and checks that SigV4 presigned PUT and GET behave like Spaces (PLAN §21.2).
  If they differ in a way that matters, Phase 1 switches to RustFS and records it here.
