# 0021. Hangfire.PostgreSql is allowed under the Hangfire LGPL exception

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: PLAN §4.1, §4.2

## Context
SPEC §10 allows only permissive licenses, with one exception: "LGPL is acceptable for Hangfire".
Hangfire needs a storage provider. The PostgreSQL provider, `Hangfire.PostgreSql` (1.21.1), is a
separate community package licensed under LGPL-3.0, so the exception had to be confirmed for it.
CLAUDE.md requires the owner's approval for any dependency without a permissive license.

## Decision
`Hangfire.PostgreSql` falls under the same LGPL exception as `Hangfire.Core` and
`Hangfire.AspNetCore`, on these conditions:
- We use the **unmodified** packages from NuGet, and never fork, patch or vendor their source.
- They run **server-side only**, inside the API container. They are never part of the mobile app.
- They are **never distributed**. The API image is deployed only to our own infrastructure and isn't
  published.

## Consequences
- The CI license gate (PLAN §4.1) allowlists exactly these three LGPL-3.0 packages. Any other LGPL or
  copyleft package still fails the build and needs the owner's approval.
- If any condition stops holding (for example, publishing the API image or needing a patched
  provider), the exception has to be reviewed again in a new ADR.

## Amendment (Phase 2, 2A, 2026-12-06)
- **`Hangfire.NetCore` 1.8.25** comes in with `Hangfire.AspNetCore`. It's part of the same Hangfire project
  under the same licence (Hangfire.Core's `LICENSE.md`: "LGPL v3 License ... either version 3 of the
  License, or (at your option) any later version", or a paid commercial licence), so it falls under this
  exception on the same conditions. Four packages, not three.
- **How the gate allows them**: the packages ship their licence as a file, which `nuget-license` can't read.
  `backend/license-overrides.json` gives exactly these four packages, at their exact versions, the licence
  `LicenseRef-Hangfire-LGPL-3.0-or-later-ADR-0021`, and only that token is added to
  `allowed-licenses.json`. Any other LGPL package, or a new Hangfire version, still fails until the
  override is updated deliberately.
- **Newtonsoft.Json**: Hangfire.Core accepts Newtonsoft.Json 11.0.1 or later, and 11.0.1 has a
  high-severity advisory (GHSA-5crp-9r3c-p9vr). The patched 13.0.4 (MIT) is referenced directly.
