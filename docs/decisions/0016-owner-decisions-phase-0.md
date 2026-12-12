# 0016. Owner decisions from Phase 0 (D20 and the open questions)

Status: Accepted (owner, 2026-12-02; amended in the Phase 0 review the same day; amended 2026-12-12, the placeholder app ID through 2C, see the end) · Changes: SPEC header, §3, §2.7, F25, F36, §14, §17, §18 D20, §19

## Context
SPEC D20 and the `[bracket]` placeholders were left for the owner. These answers were given on
2026-12-02, in reply to the Phase 0 step 1 questions.

## Decision

| Topic | Decision |
|---|---|
| App name | Not decided. **Kitaab** is the permanent internal name, used in documents and code identifiers (ADR-0019). Never user-facing |
| Android application ID / iOS bundle ID | Chosen once the domain is chosen. Same ID on both platforms, with `.dev` and `.staging` suffixes for the other flavors. Phase 1 uses a placeholder; the real ID is set before Phase 2, before any Google OAuth client or Play upload (confirmed in the Phase 0 review) |
| Domain | Not bought yet. Bought before Phase 2, with DNS on Cloudflare |
| Owner name | Left out of the spec for now |
| Team | Solo developer |
| Hosting | DigitalOcean Frankfurt (ADR-0005) |
| Monetization | Free in v1 (entitlements exist, free plan only). Freemium from v1.1 |
| Ads | **None** |
| SMS exception (F25) | Pursued later: after notification auto-entry (v1.1.4) is live |
| Brand inputs | None. PLAN §12 proposed three visual directions; A, Sukoon, was chosen (ADR-0025) |
| AI provider | Claude API; final choice at v1.1.6 |
| Urdu font | Noto Nastaliq Urdu (ADR-0015) |
| Crash reporting | On by default, PII scrubbed, disclosed, can be turned off (ADR-0003) |
| Budget | As little as possible. Cheapest setup that meets the spec; staging only during development; production in Phase 7; the monthly cost is shown before anything is created (ADR-0005) |
| Store accounts | Individual (Play in v1; Apple in v1.1) |
| Devices | No Mac and no iPhone. The reference device is the owner's low-end Android phone (2–4 GB RAM; model to be recorded in PROGRESS.md) |
| Platforms | v1 is Android-only (ADR-0001) |
| GitHub | The owner creates a private repo and sends the URL |
| Git layout | The first commit on `main` holds the original CLAUDE.md and SPEC.md. Each phase gets a branch (`phase-0-discovery` first) |
| Repository location | Stays at `E:\C Work\GitHub\Budget-Tracker` (changed by the owner on 2026-12-02; the earlier plan was to move it to `C:\dev\budget-tracker`). If the space in the path breaks a build tool, the owner decides then (PLAN R16) |
| Dev machine | Stays on the current Windows build for now (changed by the owner on 2026-12-02; no Windows 11 upgrade). If Docker Desktop won't install, the owner decides then (PLAN R16) |
| Minimum user age | 16+, to be confirmed by a lawyer |

## Consequences
- SPEC §3 is filled in. F36 no longer mentions ads. F25 records the timing.
- PLAN §20 turns these into a setup timeline.

## Amendment (owner, 2026-12-12): the placeholder app ID through 2C
### Context
The table above says the real application ID is set "before Phase 2, before any Google OAuth client or Play
upload". Phase 2's plan then moved the domain and app name to "before 2C". At the start of 2C (2026-12-12) the
name, the domain and therefore the ID are still open, and 2C needs a Google Android OAuth client to build and
test Google sign-in on the development phone.

### Decision
- **2C keeps the placeholder** `com.example.kitaab` (`.dev` for the dev flavor, `.staging` for staging). The
  permanent namespace `kitaab.app` (ADR-0019) is unaffected.
- **The real name, domain and application ID are chosen before the first Google Play upload (Phase 3).** This
  is a hard deadline: Play never lets an app's ID change after the first upload, and it refuses IDs under
  `com.example`.
- **The Google Android OAuth client for 2C** is made for `com.example.kitaab.dev` and the SHA-1 of the
  development PC's new debug key (the old one was lost with a Windows reinstall; the SHA-1 is recorded in
  `docs/PROGRESS.md`, never the keystore). It's replaced, together with the web client if needed, when the ID
  changes. Neither client ID is a secret.

### Consequences
- Google sign-in can be built and checked on the phone in 2C without waiting for the domain.
- Changing the ID later touches `applicationId` in `mobile/android/app/build.gradle.kts`, the Google clients,
  the dev intent filters (replaced by App Links in Phase 4 anyway) and any doc naming the placeholder. Nothing
  on the server depends on it.
- PLAN §19 Phase 3 and §20 carry the deadline.
