# Progress log

## ▶ Resume point (read this first)

- **Current state**: Phase 0 (discovery and design) is **complete and waiting for the owner's review**.
  - Branch: `phase-0-discovery`. Not pushed yet, because no GitHub remote exists.
  - `main` holds only the original CLAUDE.md and SPEC.md (commit `f5c59af`).
  - There is **no app code** yet.
- **Next action**: the owner reviews `docs/PLAN.md`, `contracts/sync-protocol.md`, `docs/decisions/`
  and the SPEC.md diff on this branch, then answers PLAN §21.1. After approval, Phase 1 starts the way
  CLAUDE.md "How Each Phase Runs" describes: resume, then plan in plan mode, then wait for the OK.
- **Phase 1 can't start until the owner has:**
  1. Upgraded the dev machine to Windows 11 (it runs pre-release build 21996, "Dev").
  2. Moved the repository to `C:\dev\budget-tracker`.
  3. Installed the tools listed below.
  4. Created the private GitHub repo and sent the URL (then: `git remote add origin <url>`, push
     `main` and `phase-0-discovery`).
  5. Picked the visual direction (PLAN §12: A Sukoon, B Siyahi or C Bahaar).
  6. Answered PLAN §2.3 and §21.1 (ADR-0018 SeaweedFS, codename in code, iOS as v1.1.0, audit
     retention, Hangfire.PostgreSql, the C# vector-runner timing, CLAUDE.md wording).
  7. Sent the reference phone's model.
  8. Chosen the domain name, which fixes the app ID. Otherwise Phase 1 uses a placeholder until
     Phase 2.

## Phase 0 summary (2026-12-02)

**Step 1** (questions and answers): the owner answered every open question and approved all
proposals, including D1–D19 and the six Section 4 proposals.

**Step 2** (this branch) wrote:
- `docs/PLAN.md`: decisions, architecture, tech stack with exact versions and licenses, folder
  structure, domain rules, PostgreSQL and Drift schemas, API, screens and wireframes, three visual
  directions with measured contrast, analytics, security, operations and costs, test vectors, risks,
  acceptance criteria per phase, the owner's timeline, open items.
- `contracts/sync-protocol.md`: protocol v1, message formats, merge rules, the device engine, sequence
  diagrams, 35 required scenarios.
- `docs/decisions/0001`–`0018`: ADRs (0018 is *Proposed*).
- `docs/SPEC.md`: approved changes applied (list below).
- `.gitattributes`: LF line endings; generated files marked `linguist-generated` (ADR-0008).

### ADRs

| ADR | Title | Status |
|---|---|---|
| 0001 | v1 ships on Android only | Accepted |
| 0002 | Local DB encryption: SQLite3MultipleCiphers | Accepted (Phase 1 spike pending) |
| 0003 | Crash reporting: Sentry, on by default | Accepted |
| 0004 | Product analytics: PostHog Cloud EU | Accepted |
| 0005 | Hosting: DigitalOcean fra1; staging only during development | Accepted |
| 0006 | Transactional email: Postmark over SMTP | Accepted |
| 0007 | Build and release: GitHub Actions only in v1 | Accepted |
| 0008 | Generated code is committed and verified in CI | Accepted |
| 0009 | Deterministic ID rules | Accepted |
| 0010 | Merge rules for collections, and what `baseVersion` is for | Accepted |
| 0011 | Local book data deleted only on confirmed revocation | Accepted |
| 0012 | Refresh-token grace window of 60 seconds | Accepted |
| 0013 | Deleted data can remain in backups for up to 60 days (disclosed) | Accepted |
| 0014 | Dependency and native-library policy | Accepted |
| 0015 | Urdu typeface: Noto Nastaliq Urdu, Naskh fallback | Accepted (Phase 1 benchmark pending) |
| 0016 | Owner decisions from Phase 0 (D20) | Accepted |
| 0017 | SPEC §18 defaults confirmed | Accepted |
| 0018 | Local S3 store: SeaweedFS instead of MinIO | **Proposed, needs owner approval** |

### SPEC.md changes made in Phase 0 (owner-approved)

| Section | Change | ADR |
|---|---|---|
| Title, status, §1 | Codename; owner name removed; brackets note | 0016 |
| §2.2, §3, §4.2, F2, F32, F37, §11 iOS, §16 CI/CD, §17 App Store, §19 | v1 is Android-only; iOS items tagged [v1.1, with iOS] | 0001 |
| §2.3, §11 crash/analytics, F33 | Crash reporting on by default and switchable | 0003 |
| §2.7 | No brand inputs; Nastaliq with Naskh fallback | 0016, 0015 |
| §3 | Settings table filled in (codename, IDs, domain, team, platforms, hosting, AI, monetization, store accounts, minimum age) | 0016, 0005 |
| F2 tokens | 60 s same-device refresh grace | 0012 |
| F3, §9 IDs | Scoped UUIDv5 namespaces, derive-at-creation, guest-merge remapping; tag names not unique | 0009 |
| §9 merge rules | Sets, keyed maps, unit fields; the role of `baseVersion`; merged-state validation | 0010 |
| §9 access loss | Delete only on a confirmed `book_access_revoked` | 0011 |
| F25 | SMS exception pursued after v1.1.4 | 0016 |
| F36 | No ads | 0016 |
| §10 dependencies, §11 stack/Android, §13 uploads | No QuestPDF/ImageSharp; Polly only indirectly; pinned code-generation set; 16 KB CI check; server rejects EXIF | 0014 |
| §14 | Minimum age 16+; backups up to 60 days disclosed | 0016, 0013 |
| §15 | Reference device = the owner's low-end phone | 0016 |
| §16 environments | Staging only during development; production in Phase 7; costs approved first | 0005 |
| §18 | Decision column replaced with Phase 0 results | 0002–0008, 0016, 0017 |

**Not changed, pending owner approval:**
- SPEC §16 still names MinIO (ADR-0018 proposes SeaweedFS).
- CLAUDE.md still says "App Store and Play Store", and lists Apple sign-in in Phase 2 (PLAN §21.1).

## Dependencies added

None yet; Phase 0 is documents only. PLAN §4 lists the versions and licenses Phase 1 will pin. Each
dependency is added to this table when it's introduced:

| Package | Version | License | Reason | Phase |
|---|---|---|---|---|

## Machine-drafted Urdu awaiting native review

- PLAN §6.9: Urdu names for the 44 seeded categories (ship in Phase 4).
- PLAN §6.10: Urdu quick-text keywords (ship in Phase 4).
- PLAN §12.1: the direction names (Sukoon, Siyahi, Bahaar). These are design labels only and aren't shipped.

## Reference device

- Model: **TBD** (the owner will send it). Low-end Android, 2–4 GB RAM. It's the §15 reference.

## Development machine (checked 2026-12-02)

| Item | Status |
|---|---|
| OS | Windows "10 Pro", build **21996.1** (2021 pre-release "Dev" build) → upgrade to Windows 11 (the i7-8550U is supported; TPM 2.0 must be on) |
| RAM / disk | 15.4 GB RAM; C: 132 GB free; E: 16 GB free → the repo moves to C: |
| Git | 2.56.0 ✓ (set `core.longpaths true`) |
| .NET SDK | 10.0.401 ✓ (update to the latest 10.0.4xx patch); 11.0.100 is also installed, so the repo pins 10.0 with `global.json` |
| Node.js | v26.12.0 (not required) |
| Missing | GitHub CLI, Docker Desktop (WSL 2), WSL status unknown, Flutter 3.50.1, Android Studio + SDK 36 / NDK / cmdline-tools, VS Code Dart + Flutter extensions |

## Setup required from the owner

See PLAN §20 for the full timeline with costs. The steps for Phase 1 are under "Resume point" above.

## Unverified items

PLAN §21.2 lists everything that couldn't be verified in Phase 0, and the phase in which each gets
checked.

## Log

- **2026-12-02**
  - Phase 0 step 1: read CLAUDE.md and SPEC.md; checked the package status and costs; sent the
    questions; the owner answered.
  - Phase 0 step 2: `git init`; committed the original files on `main`; wrote the Phase 0 documents on
    `phase-0-discovery`; committed them.
  - Stopped for the owner's review.
