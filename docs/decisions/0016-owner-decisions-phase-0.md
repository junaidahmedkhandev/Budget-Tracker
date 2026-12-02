# 0016. Owner decisions from Phase 0 (D20 and the open questions)

Status: Accepted (owner, 2026-12-02; amended in the Phase 0 review the same day) · Changes: SPEC header, §3, §2.7, F25, F36, §14, §17, §18 D20, §19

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
