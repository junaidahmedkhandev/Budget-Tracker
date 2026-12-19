# Kitaab: Phase 0 Plan

Status: **Accepted** (owner, 2026-12-02; Phase 0 approved) · Visual direction: A, Sukoon (ADR-0025)

**Kitaab** is the permanent internal name, used in these documents and in code identifiers (.NET
namespaces, the Dart package name). It is never shown to users, and it doesn't change when the product
name is chosen. The product name appears only in display strings, the store listing and the app ID
(ADR-0019).

## 1. How to use this plan

- `docs/SPEC.md` says *what* we build; this plan says *how*. If they disagree, the spec wins unless an
  ADR says otherwise.
- **v1 ships on Android only** (ADR-0001). All app code stays cross-platform, so adding iOS in v1.1
  needs no rework (§3.4 lists the rules).
- "**Verify in Phase N**" marks a fact that couldn't be confirmed in Phase 0. §21 collects all of them.
- Each phase starts by reading its section in §19, `docs/PROGRESS.md`, and the spec sections it cites.
- The sync protocol lives in `contracts/sync-protocol.md`; §9 here only summarizes it.

Contents: 2 Decisions · 3 Architecture · 4 Tech stack · 5 Folder structure · 6 Domain model and rules ·
7 PostgreSQL schema · 8 Drift schema · 9 Sync summary · 10 API · 11 Screens and flows ·
12 Visual direction · 13 Localization · 14 Analytics and metrics · 15 Security and privacy ·
16 Environments, operations, costs · 17 Testing and shared test vectors · 18 Risk register ·
19 Phases and acceptance criteria · 20 Owner setup timeline · 21 Open items

## 2. Decisions

### 2.1 SPEC §18 decisions (approved by the owner on 2026-12-02)

| # | Decision | Result | Why | ADR |
|---|---|---|---|---|
| D1 | Local DB encryption | **Changed**: SQLite3MultipleCiphers through the `sqlite3` build hook (`source: sqlite3mc`). Random 256-bit key in Android Keystore. Database and key excluded from Android Auto Backup. A Phase 1 spike checks FTS5, 16 KB page alignment and startup cost; the fallbacks are listed in the ADR. | `sqlcipher_flutter_libs` stopped doing anything as of 0.7.0, and Drift now recommends SQLite3MultipleCiphers (drift 2.35.4, sqlite3 3.9.2). | 0002 |
| D2 | PDF export [v1.1] | Confirmed, tried in this order: Dart `pdf` package → on-device HTML-to-PDF with the `printing` package → server-side with a permissively licensed library. QuestPDF is excluded. | Nastaliq shaping is the risk; the order keeps it on the device if possible. | 0017, 0014 |
| D3 | Exchange rates [v1.1] | Confirmed: Frankfurter v2 with a configurable fallback. Verify PKR coverage at v1.1.2. | Free, open source, self-hostable. | 0017 |
| D4 | Shared-book realtime [v1.1] | Confirmed: FCM silent "tickles" plus pull, no websockets. | No socket infrastructure to run alone. | 0017 |
| D5 | Recurrence format | Confirmed: a small custom rule model (§6.6) with shared test vectors. | Our schedules are a small subset of RRULE, and a small model is easier to make identical in C# and Dart. | 0017 |
| D6 | Dart API client | Confirmed: DTOs generated from `contracts/openapi.json` with `swagger_parser` 2.4.0 (models only); the sync client is hand-written. | Prevents DTOs drifting from the server without adding a Java toolchain. | 0017 |
| D7 | Crash reporting | **Sentry** (EU region) for the app and the API. **On by default**, PII scrubbed, disclosed, can be turned off in Settings. | One tool for both stacks; release health gives crash-free sessions; keeps Firebase out of v1. | 0003 |
| D8 | Product analytics | **PostHog Cloud EU**, opt-in, anonymous events only (§14). | Measures retention with a random install ID, has an EU region, MIT SDK. | 0004 |
| D9 | Subscriptions [v1.1] | Confirmed: RevenueCat, decided at v1.1.10. | Avoids building receipt validation for two stores. | 0017 |
| D10 | AI provider [v1.1] | Confirmed: Claude API. `claude-haiku-5-5` for parsing, `claude-sonnet-5-5` for chat. Final choice at v1.1.6. | No-training terms, structured outputs. | 0017 |
| D11 | Receipt OCR [v1.1] | Confirmed: on-device ML Kit first (Play Services model on Android), AI as fallback. | Private by default; small download. | 0017 |
| D12 | Hosting | **DigitalOcean Frankfurt (fra1)**: App Platform + Managed PostgreSQL 18 + Spaces. Only staging runs during development; production is created in Phase 7. Costs are shown before anything is created. | Fewest moving parts; S3-compatible as the spec requires; sync isn't latency-sensitive. | 0005 |
| D13 | Email provider | **Postmark**, sent over SMTP with MailKit. Paid only once staging needs real email. Mailpit locally. | Good transactional delivery; SMTP keeps one adapter for local and cloud. | 0006 |
| D14 | Certificate pinning | Confirmed: not in v1; revisit in Phase 7. | Outage risk outweighs the benefit for v1. | 0017 |
| D15 | Minimum OS versions | **Android minSdk 24**, targetSdk and compileSdk **36**. iOS 15.0 when iOS ships (v1.1). minSdk 24 is kept on purpose to reach older phones; raising it needs the owner's approval. | These are Flutter 3.50's own minimums; Play requires API 36 since 31 Aug 2026. | 0017, 0026 |
| D16 | Build and release | v1: **GitHub Actions only**. v1.1: Codemagic for iOS builds. | No iOS in v1, so no macOS minutes. | 0007 |
| D17 | Generated code | **Commit** generated files. CI re-runs code generation and fails on any difference. Generated files are marked `linguist-generated`. | A fresh clone or session builds immediately, and drift is still caught. | 0008 |
| D18 | Apple sign-in on Android | Confirmed: not offered. In v1.1 it is iOS only, and "add a password" covers moving devices. | — | 0017 |
| D19 | Sharing granularity [v1.1] | Confirmed: whole books. | — | 0017 |
| D20 | Owner decisions | Permanent internal name Kitaab (ADR-0019); app ID chosen with the domain (placeholder in Phase 1, real ID before Phase 2); domain bought before Phase 2 (Cloudflare DNS); solo developer; free v1, freemium v1.1; **no ads**; SMS exception pursued after v1.1.4; no brand inputs; individual store accounts; minimum age 16+ (to be confirmed by a lawyer). | Owner answers, 2026-12-02. | 0016 |

### 2.2 Other approved decisions

| ADR | Decision |
|---|---|
| 0001 | v1 is Android-only. iOS, Sign in with Apple, the Apple developer account, Apple's private email relay and Codemagic move to v1.1, as their own sub-phase. It starts once the owner has an iPhone, and the owner chooses its position then. All code stays cross-platform. |
| 0009 | Deterministic-ID rules: book-scoped UUIDv5 namespaces, IDs derived only at creation, behavior on rename and recreate, ID remapping when merging guest data. |
| 0010 | Collection merges: sets merge as adds and removes, keyed maps merge per key, split shares merge as one unit. Defines what `baseVersion` is for. |
| 0011 | A book's local data is deleted only on a `book_access_revoked` error that `GET /v1/books` confirms. |
| 0012 | Refresh-token grace window: 60 seconds, same device only, returns the same new token. Reuse after the window revokes the session. |
| 0013 | The privacy policy discloses that deleted data can remain in backups for up to 60 days. |
| 0014 | Dependency and native-library policy: no QuestPDF or ImageSharp; Polly only through Microsoft packages; a pinned, compatible code-generation set; a CI check for 16 KB page alignment. |
| 0015 | Urdu typeface is Noto Nastaliq Urdu. Phase 1 benchmarks it on the reference phone; if it's too slow, dense screens use Noto Naskh Arabic. |
| 0026 | Device reach (owner, Phase 1): minSdk 24 kept; native code for armeabi-v7a, arm64-v8a and x86_64, checked in CI; no required hardware features; designed for 1–2 GB RAM phones with a memory budget (§3.4). |

### 2.3 Decided in the Phase 0 review (owner, 2026-12-02)

| Item | Decision | ADR |
|---|---|---|
| Local S3 store | **SeaweedFS** (Apache-2.0) replaces MinIO, with RustFS as the fallback. SPEC §16 and CLAUDE.md updated. | 0018 |
| Internal name | **Kitaab** is permanent, in namespaces and as the Dart package name. The product name appears only in display strings, the store listing and the app ID. | 0019 |
| iOS | **Not** the first v1.1 sub-phase. Team books stay first. iOS is its own v1.1 sub-phase, starting once the owner has an iPhone; the owner chooses its position then. | 0001 |
| Audit-log retention | 12 months; pseudonymized when the account is purged. | 0020 |
| Hangfire.PostgreSql | Allowed under the Hangfire LGPL exception: unmodified NuGet packages, server-side only, never distributed. | 0021 |
| C# test-vector runners | As proposed in §17.2: a stack gets a suite's runner when it first uses the rule. | 0022 |
| CLAUDE.md | Updated: Play Store in v1 and App Store in v1.1; Google sign-in only in Phase 2; SeaweedFS as the local S3 store; the iOS sub-phase in the v1.1 list. Nothing else changed. | 0001, 0018 |
| App ID | A placeholder in Phase 1; the real ID before Phase 2. | 0016 |
| Period names | Start day 1–15: named after the month the period starts in. Start day 16–31: named after the following month. The date range is always shown (§6.3). | 0023 |
| Forgotten PIN | Can be reset after confirming the phone's screen lock, fingerprint or face, if the user allowed it. They're asked once when they turn on app lock: default Allow, with a one-line warning, changeable in Settings > App lock, not asked without a screen lock. §15.4 covers what happens when reset is off. | 0024 |
| Visual direction | **A, Sukoon.** Phase 1 builds A's tokens only (§12). | 0025 |
| SPEC §14 | Retention line added: security audit events 12 months, pseudonymized on account purge. | 0020 |
| Phase 0 | Approved. PLAN and `contracts/sync-protocol.md` are accepted. | — |
| Technical fixes | The `-extra` chiseled image plus an NFKC startup self-test (§4.4); FTS5 `contentless_delete=1` (§8); a test photo with an EXIF orientation tag in Phase 4 (§19). | — |

### 2.4 Design choices made in this plan (approved in the Phase 0 review, with the period-name change)

- **Unverified email can still sync.** Sign-in works before the email is verified, so onboarding stays
  under 60 s, but a banner keeps asking. Changing the email, adding a password, exporting data and
  linking Google all need a verified email.
- **Period names** (ADR-0023). If a budget or report month starts on day 1–15, it's named after the month
  in which it starts. If it starts on day 16–31, it's named after the following month. The date range is
  always shown, e.g. "December 2026 · 25 Nov – 24 Dec" and "December 2026 · 1 Dec – 31 Dec". §6.3 has the
  full rule, including years.
- **Variable-amount recurring rules must be confirm-first**, because there's no amount to post automatically.
- **Recurrence weeks are ISO weeks** (starting Monday), whatever the book's week-start day. Changing a
  book setting then never moves scheduled occurrences.
- **Tag names aren't unique-constrained**, the same as account and category names. Duplicates created
  offline are merged by the user.
- **Admin is a CLI inside the API binary**, run with `doctl apps console`, so there's no public admin
  surface. The Hangfire dashboard exists only in local development.
- **The website** is plain static HTML on App Platform's free static-site tier.
- **Feedback** goes through an in-app form to `POST /v1/feedback`, not through an email app.

## 3. Architecture

### 3.1 System context (v1)

```mermaid
flowchart LR
  subgraph Phone["Android phone"]
    UI["Flutter UI"] --> DB[("Drift / SQLite3MultipleCiphers")]
    UI --> SE["Sync engine"]
    SE --> DB
    WM["WorkManager, hourly"] --> SE
  end
  SE -- "HTTPS JSON (gzip)" --> API["ASP.NET Core API + Hangfire<br/>App Platform fra1"]
  UI -- "presigned PUT/GET" --> SP[("DO Spaces: receipts")]
  API --> PG[("Managed PostgreSQL 18")]
  API --> SP
  API -- "SMTP" --> PM["Postmark"]
  WEB["Static website<br/>App Platform free tier"] -- "verify / reset forms" --> API
  UI -. "opt-in events" .-> PH["PostHog Cloud EU"]
  UI -. "crashes (default on)" .-> SN["Sentry EU"]
  API -. "errors" .-> SN
```

### 3.2 Device vs server (v1)

The split in SPEC §4.1 holds. For v1 specifically:

- **Device**:
  - Drift is the UI's only data source. Every write is one local transaction plus a sync-queue entry.
  - Computes balances, reports, budget progress, calendar totals, insights and search (FTS5).
  - Generates recurring occurrences with deterministic IDs, and schedules local reminders and budget alerts.
  - Produces CSV exports and the encrypted local backup.
  - Compresses receipts and strips their metadata before upload.
- **Server**:
  - Owns accounts, sessions, books and membership.
  - Is authoritative for sync: ordering, validation, authorization and merging.
  - Presigns and validates attachments.
  - Handles entitlements, remote config, email (through an outbox), full data export, account deletion
    and purge, retention jobs, and the audit log.
- **Not in v1**: FCM, exchange rates, parser definitions, AI, imports, subscriptions, iOS.

### 3.3 Backend (ASP.NET Core 10, modular monolith)

**Projects**. Project references enforce the layers at compile time:

| Project | References | Contains |
|---|---|---|
| `Kitaab.Domain` | nothing | Shared kernel (Money, Currency, LocalDate helpers, IDs, Result/Error), module domain models and rules. No EF Core or ASP.NET. |
| `Kitaab.Application` | Domain | Commands, queries, handlers, validators, ports (interfaces) per module and feature. |
| `Kitaab.Infrastructure` | Application, Domain | EF Core (DbContext, configurations, migrations), S3 storage, SMTP email, Hangfire jobs, Identity, token services, observability. |
| `Kitaab.Api` | Application, Infrastructure | Composition root, Minimal API endpoints, middleware, ProblemDetails mapping, admin CLI verbs. |

**Modules** are folders inside each project, organized by module and then by feature: Identity, Books,
Ledger (accounts, categories, tags, transactions, templates, keyword rules, recurring rules, budgets),
Sync, Attachments, Notifications (email and outbox), Entitlements, Admin (remote config, feedback,
maintenance jobs, admin CLI). Rates, AI and Import arrive in v1.1.

**Rules enforced by architecture tests (ArchUnitNET):**
- Domain depends on nothing; Application doesn't depend on Infrastructure or Api.
- A module uses another module only through `<Module>.Contracts` (interfaces and DTOs).
- Endpoints call only handlers and contain no business logic.
- `IgnoreQueryFilters` appears only under `Admin`, and each use has a comment.
- No `DateTime.Now` / `DateTime.UtcNow` / `DateTimeOffset.UtcNow` outside `TimeProvider` adapters.
- No `double` or `float` in Domain or Application.

**CQRS.** Plain `ICommandHandler<TCommand, TResult>` and `IQueryHandler<TQuery, TResult>` classes,
registered by convention. A decorator runs the FluentValidation validators. No MediatR.

**Persistence.**
- One `KitaabDbContext`, one migration history, and one PostgreSQL schema per module.
- Names are snake_case (EFCore.NamingConventions). Optimistic concurrency uses `version`.
- Every book-scoped entity has a **membership query filter** whose parameter is the caller's set of
  active book IDs. Cross-book maintenance jobs live in the Admin module, the only place allowed to
  bypass the filter.
- Migrations ship as EF Core migration bundles, run by an App Platform pre-deploy job.

**Sync writer.** `SyncWriter` is the only code that assigns `change_seq`. It takes the scope's row lock
(`SELECT … FOR UPDATE` on `sync.scopes`) and holds it until commit. Push handlers, jobs and admin
commands all write through it, so sequence order equals commit order.

**Background jobs.** The Hangfire server runs inside the API process in v1 (one container), with
PostgreSQL storage in the `hangfire` schema. **Hangfire is added in Phase 2, together with its first
job, the outbox dispatcher** (owner, Phase 1 plan); Phase 1 doesn't wire it. The jobs:

| Job | Schedule |
|---|---|
| Outbox dispatch | enqueued right after the transaction that writes an outbox row commits, plus a sweep every minute (Hangfire's recurring jobs are minute-based: no seconds in its cron; checked in Phase 2, so the earlier "every 30 s" became this) |
| Refresh-grace copy erasure (ADR-0012) | every minute |
| Login-throttle purge (rows idle 24 h) | daily |
| Tombstone purge | daily |
| Orphaned-file cleanup | daily |
| Account purge | daily |
| Book purge | daily |
| Export builder | on demand |
| Idempotency and applied-change cleanup | daily |
| Sync daily stats | daily (§14.4) |

**Outbox.**
- An email is written to `notifications.outbox_messages` in the same transaction as the change that
  causes it, and dispatched at least once.
- Payloads contain no secrets. Verification and reset tokens are generated at send time from the user ID.

**Observability.**
- Serilog writes compact JSON to stdout. An enricher (`SensitiveDataEnricher`) runs on every event. It
  drops denylisted properties at any depth, and redacts email addresses, JWTs and bearer tokens inside
  string values. Request and response bodies are never logged.
- OpenTelemetry traces, metrics and logs are exported over OTLP when `Otel__Endpoint` is set.
- Sentry runs with `SendDefaultPii=false` and a scrubbing `SetBeforeSend`.
- A correlation-ID middleware echoes `X-Correlation-Id`.
- Health endpoints: `/health/live` (process) and `/health/ready` (database and object storage).

**HTTP pipeline order:**
1. Forwarded headers (App Platform's proxy).
2. Correlation ID.
3. Exception handler → ProblemDetails.
4. HSTS and security headers.
5. Request size limit (2 MB; push bodies are gzip-decompressed and checked against the same limit).
6. Request decompression.
7. CORS (website origin only).
8. Device headers (`X-Device-Id`, `X-App-Version`; §10.4), then the 426 app-version check (§10.1).
9. Authentication (with the per-request session check, §10.2), then the rate limiter, then
   authorization. The rate limiter comes after authentication (changed in Phase 2, 2A) so the per-user
   limit knows the user; anonymous endpoints are limited per IP or device.
10. Endpoints.

**Configuration.**
- Sources: `appsettings.json`, environment variables, user secrets locally, and App Platform
  *encrypted* environment variables in staging and production (the secret store).
- Every options class is validated at startup (`ValidateDataAnnotations().ValidateOnStart()` plus
  custom validators).

### 3.4 Mobile (Flutter 3.50, Android in v1)

**Layers in each feature** (`lib/features/<feature>/`):
- `presentation/`: widgets and Riverpod controllers. Widgets only render state and forward intents.
- `domain/`: pure Dart entities, value objects, rules and use cases, with no Flutter imports.
- `data/`: Drift DAOs, repositories, and mapping to API DTOs.

**Shared core** (`lib/core/`):

| Folder | Contents |
|---|---|
| `money` | Money, currency table, rounding, allocation, formatting |
| `time` | Clock (`package:clock`), LocalDate, periods |
| `ids` | UUIDv7, UUIDv5 |
| `text` | normalization |
| `db` | AppDatabase, migrations, encryption, key management |
| `sync` | engine, queue, rebase, scheduler, lease |
| `api` | Dio client, auth interceptor with single-flight refresh, ProblemDetails mapping |
| `design_system` | tokens, themes, components |
| `l10n` | localization |
| `analytics` | consent-gated client |
| `crash` | Sentry wrapper with toggle and scrubbing |
| `config` | flavor config, remote config, forced update |
| `security` | secure storage, app lock, PIN hashing |
| `notifications` | local notifications |
| `platform` | Kotlin channels |

**Data flow.**
1. A widget calls a controller.
2. The controller calls a use case.
3. The repository runs **one Drift transaction**: write the rows, upsert the sync-queue entry, update FTS.
4. Drift streams push the new state to the UI.
5. The sync engine is nudged (debounced 3 s).

**State.**
- Riverpod 3 with `riverpod_generator`.
- Drift queries are exposed as stream providers. Widgets watch narrow slices with `select`.
- Long lists use paged queries with `ListView.builder` and stable keys.

**Routing.**
- go_router with a `StatefulShellRoute` for the bottom navigation: Home, Transactions, Add (modal),
  Reports, More.
- Redirect guards for forced update, then onboarding not completed, then app lock.

**Startup (deferred work, §15 targets).**
- Before the first frame, only: open the database on a background isolate
  (`NativeDatabase.createInBackground`), read local settings, build the shell.
- After the first frame, in order:
  1. Crash reporting init (if on).
  2. Analytics init (if consented).
  3. Remote config fetch.
  4. Recurring backlog generation.
  5. Notification rescheduling.
  6. Sync.

**Background work.**
- A WorkManager periodic task (1 h, network required) runs the sync engine in a background isolate
  with its own database connection.
- A lease row in the local database (`sync_lease`, 2-minute expiry) keeps a foreground sync and a
  background sync from running at the same time.

**Device reach (ADR-0026).**
- minSdk 24, targetSdk and compileSdk 36. Flutter's Gradle plugin limits native code to armeabi-v7a,
  arm64-v8a and x86_64. 32-bit x86 isn't supported by Flutter.
- `android/app/src/main/AndroidManifest.xml` declares these features with `android:required="false"`:
  - `camera`, `camera.any`, `camera.autofocus`, `camera.flash`
  - `fingerprint`, `biometrics.face`, `biometrics.iris`
  - `telephony`, `wifi`, `touchscreen`, `screen.portrait`
- Code checks for the hardware before offering a feature:
  - no camera: "Take photo" is hidden, and gallery or file is offered
  - no enrolled biometrics: PIN only
  - no telephony: SMS auto-entry is hidden [v1.1]
- CI checks on the built APK and AAB (`mobile.yml`):
  - `mobile/tool/check_apk_abis.sh`: all three ABIs present, the same `.so` set in each, no other ABI,
    and `libflutter.so` and `libapp.so` present
  - `aapt2 dump badging`: no required feature, apart from `mobile/tool/allowed-required-features.txt`
    (only `android.hardware.faketouch`, which Android implies for every app)
  - `mobile/tool/check_manifest_reach.sh` (from `aapt2 dump badging`): `minSdkVersion` is 24, and the
    `INTERNET` permission is present (the Flutter template adds it only to the debug and profile
    manifests, so a release build could lose the network without anyone noticing)
  - 16 KB alignment of the 64-bit libraries (ADR-0014)

**Memory budget (1–2 GB RAM phones, ADR-0026).**

On a 1 GB phone, Android leaves a foreground app a few hundred MB before it starts killing processes.
So the budget is set well below that.

Sizes are **MiB** (1 MiB = 1,024 KiB; `dumpsys meminfo` reports KiB). How each is measured, and why,
is in ADR-0027 (owner, 2026-12-05); all screens are measured at **720 × 1600** (`adb shell wm size`, about
393 dp wide), the class of screen the 1–2 GB phones have.

| Measure | Budget or alarm |
|---|---|
| Total PSS on Home after a cold start, **release build after `cmd package compile -m speed-profile`** (what users run): one start discarded, then the median of three (`dumpsys meminfo`) | **Budget ≤ 110 MiB** |
| Peak total PSS during the memory scenario (**profile** build, just installed by `flutter drive`; sampled every second) | **Alarm ≤ 210 MiB**: a regression alarm, not what users use. The estimated release-build peak is about 130 MiB (ADR-0027) |
| Process peak RSS during the scenario (`ProcessInfo.maxRss`, checked inside the test) | **Alarm ≤ 265 MiB** |
| Peak Dart heap used during the scenario (the isolate group, sampled through the VM service by `test_driver/memory_driver.dart`) | **Budget ≤ 40 MiB** |
| Image cache (`PaintingBinding.imageCache.maximumSizeBytes`) | 24 MiB; **12 MiB** on a low-RAM device (`isLowRamDevice`, or ≤ 2 GB total RAM) |
| SQLite per connection (`configureConnection`) | `cache_size` 2 MiB; `mmap_size = 0`; `temp_store` left at the build's default, memory (`TEMP_STORE=2`), so no temporary file is written and `sqlite3.tempDirectory` needn't be set on Android. Temporary data stays small because queries are paged and reports aggregate in SQL. Moving temp data to files needs `tempDirectory` set to the app cache, proof that the temp files are encrypted, and an ADR (owner, Phase 1). At most 2 connections (UI database isolate and the background-sync isolate) |

Phase 1 measured the skeleton on the development phone (ADR-0027): Home 92.8 MiB, scenario peak
194.8 MiB PSS and 242 MiB RSS, Dart heap 22.9 MiB. When a phase grows the scenario, its new baseline
and alarm are proposed to the owner at that phase's review; a rise without a new scenario step is a
regression to explain. Claude stops and asks before changing the budget or the design.

Rules that keep the app inside the budget:
- **Lists** are paged: 50 rows per query, `ListView.builder`. Nothing loads a whole table into Dart.
- **Reports and totals** aggregate in SQL and return small result sets. A chart has at most 366 points.
- **Images** are always decoded at display size (`cacheWidth` and `cacheHeight`, `ResizeImage`).
  Receipt thumbnails (≤ 256 px) are made when the receipt is saved. Full-size images appear only in the
  viewer and are evicted when it closes.
- **Exports and backups stream** rows and files in chunks to disk. A whole export is never built in
  memory.
- **Memory pressure**: `didHaveMemoryPressure` (Android's `onTrimMemory`) clears the image cache and
  drops cached report results.
- **Isolates**: one long-lived extra isolate (the database), plus short `Isolate.run` jobs for CPU work.
  Background sync runs in WorkManager's isolate with its own connection, under the sync lease (above).
- **Fonts**: only the weights the type scale uses are bundled (§12.2).
- **No `android:largeHeap`.** It hides problems on the phones we care about.
- **Process death**: low-RAM phones kill background apps often. Every flow that leaves the app (camera,
  file picker, share sheet, Google sign-in) survives it. The entry draft is saved, and image_picker's
  lost-data recovery is used (Phase 4).

**How it's tested**:
- An integration test, `integration_test/memory_scenario_test.dart`:
  - runs a scripted scenario with a fixed data set and checks peak RSS inside the app
  - Phase 1: cold start, the five tabs, Urdu and RTL, dark mode, and the component gallery
  - it grows each phase: 10,000 transactions with scrolling, search and an attachment (Phase 4); five
    years of reports, CSV export and backup (Phase 6)
- `mobile/tool/memory_check.ps1 -Device <serial>` (ADR-0027):
  - builds, installs and compiles the dev release APK, and measures Home at the phone's own screen (for
    information) and at 720 × 1600 (judged)
  - runs the scenario at 720 × 1600 with `flutter drive --profile` and `test_driver/memory_driver.dart`
    (a release build has no VM service), sampling `dumpsys meminfo` every second and the Dart heap every
    250 ms
  - always resets the screen size and density, and stops if the size didn't apply (on MIUI, adb needs
    "USB debugging (Security settings)")
  - writes the results in MiB, with a breakdown, to `build/memory/<device>-<date>.md`, and exits with a
    failure if a budget or alarm is exceeded or the test fails
- **Where**, at every phase review, with the results in PROGRESS.md: the owner's development phone until
  release (ADR-0026 amendment; its numbers are optimistic). Before release: a 1–2 GB phone or emulator
  with Android 7.0 (API 24), the floor for both RAM and OS version, one with 2 GB and a current Android,
  and the 2–4 GB reference phone (SPEC §15).

**Errors.**
- `FlutterError.onError` and `PlatformDispatcher.onError` go to the crash wrapper.
- Domain and data errors are a sealed `AppFailure` type.
- ProblemDetails `code` values map to localized messages through one table (§10.5).

**Platform code.** One Kotlin channel (`core/platform/window_security`):
- `FLAG_SECURE`, used when screenshot blocking is on.
- `setRecentsScreenshotEnabled(false)` on Android 13+, which hides content in the app switcher.
- On Android 7–12, hiding content in the switcher requires `FLAG_SECURE`, which also blocks screenshots.

**Cross-platform rules (ADR-0001):**
- No `dart:io` `Platform` checks outside `core/platform/`.
- Every plugin we adopt must support iOS (checked in the dependency review).
- iOS-specific settings are recorded in `docs/PROGRESS.md` as they come up.

### 3.5 Main flows

1. **Local write**: one Drift transaction (rows, queue entry, FTS) → UI updates from the stream →
   haptic feedback → sync nudge.
2. **Sync cycle** (per scope):
   1. Take the lease.
   2. Refresh the access token if needed.
   3. Push pending changes in batches of 500 or fewer, each with a persisted `Idempotency-Key`.
   4. Apply the per-change results (versions, conflicts into the inbox).
   5. Pull pages until `hasMore` is false. Each page is applied, and the cursor advanced, in one local transaction.
   6. Release the lease.
3. **Attachment**:
   1. Pick or capture the file.
   2. Compress on device and save it locally:
      - longest side ≤ 2048 px
      - the EXIF orientation applied to the pixels first, so the photo stays upright
        (flutter_image_compress `autoCorrectionAngle: true`)
      - re-encoded as JPEG with the metadata dropped (`keepExif: false`)
   3. Save the metadata in the transaction aggregate.
   4. After the server applies that change, request a presigned PUT.
   5. Upload (Wi-Fi only if the user chose that).
   6. Call `complete`; the server checks magic bytes, size and metadata.
   7. Other devices download on demand through a presigned GET.

## 4. Tech stack (exact versions and licenses)

These are the latest stable versions on 2026-12-02, read from nuget.org and pub.dev on that day.
Phase 1 pins them in `Directory.Packages.props` and `pubspec.yaml`/`pubspec.lock`. If Phase 1 has to
use a different version (for example to resolve a conflict), it updates this table and records why in
PROGRESS.md.

### 4.1 Licensing policy (SPEC §10, ADR-0014)

- **Allowed**: MIT, BSD-2-Clause, BSD-3-Clause, Apache-2.0, ISC, PostgreSQL License, Zlib,
  Unicode-3.0, and OFL-1.1 (fonts only).
- **LGPL-3.0**: allowed only for Hangfire: Hangfire.Core, Hangfire.AspNetCore and Hangfire.PostgreSql
  (ADR-0021). They must be the unmodified packages from NuGet, run server-side only, and never be
  distributed.
- **Android Software Development Kit License**: allowed only for the Google libraries that
  `google_sign_in_android` brings in (`googleid`, `play-services-auth` and the Play services libraries they
  depend on; ADR-0030 lists each with its version), unmodified, from Google's Maven repository, and not used
  directly by our code. A newer version is covered while its licence stays the same.
- **Anything else** needs the owner's approval first.
- CI enforces this: `nuget-license` with an allowlist for .NET, and `very_good_cli packages check
  licenses` for Dart. Android (Gradle) libraries aren't checked by CI yet (ADR-0030): each plugin update is
  checked by hand.
- **Excluded by name**: MediatR, AutoMapper, FluentAssertions 8+, MassTransit 9+, QuestPDF,
  ImageSharp, direct references to Polly 9+ (Open Source Maintenance Fee).

### 4.2 Backend (.NET)

| Package | Version | License | Purpose |
|---|---|---|---|
| .NET SDK / runtime | SDK **10.0.401** (installed); runtime 10.0.x | MIT | `global.json` pins `10.0.401` with `rollForward: latestPatch`, so any newer 10.0.4xx patch also works (owner, Phase 1 plan). It's needed because .NET 11 is also installed on the dev machine |
| Microsoft.AspNetCore.OpenApi | 10.0.16 | MIT | OpenAPI document |
| Microsoft.Extensions.ApiDescription.Server | 10.0.16 | MIT | Exports `openapi.json` at build time to `contracts/` |
| Scalar.AspNetCore | 3.5.0 | MIT | API reference UI, outside production only |
| Microsoft.AspNetCore.Authentication.JwtBearer | 10.0.16 | MIT | ES256 JWT validation; also validates Google ID tokens through its IdentityModel dependency |
| Microsoft.AspNetCore.Identity.EntityFrameworkCore | 10.0.16 | MIT | Users, password hashing, external logins (`IdentityUserContext`, no roles) |
| Microsoft.AspNetCore.DataProtection.EntityFrameworkCore | 10.0.16 | MIT | Data Protection keys in PostgreSQL (email tokens, refresh-token grace payload) |
| Microsoft.EntityFrameworkCore / .Design | 10.0.16 | MIT | ORM, migrations |
| Npgsql.EntityFrameworkCore.PostgreSQL | 10.0.4 | PostgreSQL | EF Core provider |
| EFCore.NamingConventions | 10.0.1 | Apache-2.0 | snake_case names |
| FluentValidation (+ .DependencyInjectionExtensions) | 12.2.0 | Apache-2.0 | Validation |
| Hangfire.Core / Hangfire.AspNetCore (+ Hangfire.NetCore) | 1.8.25 | LGPL-3.0-or-later | Background jobs (§10 exception, ADR-0021 amended in Phase 2: NetCore comes with AspNetCore; the licence gate names the four packages by version) |
| Hangfire.PostgreSql | 1.21.1 | LGPL-3.0 | Hangfire storage (approved under the Hangfire exception, ADR-0021) |
| Serilog.AspNetCore | 10.0.0 | Apache-2.0 | Structured logging (the 10.x line matches .NET 10) |
| Serilog.Formatting.Compact | 3.1.0 | Apache-2.0 | JSON log format |
| Serilog.Sinks.OpenTelemetry | 4.3.1 | Apache-2.0 | Logs over OTLP |
| OpenTelemetry.Extensions.Hosting / .Exporter.OpenTelemetryProtocol | 1.22.0 | Apache-2.0 | Traces and metrics |
| OpenTelemetry.Instrumentation.AspNetCore / .Instrumentation.Http | 1.21.0 | Apache-2.0 | Traces and metrics |
| Npgsql.OpenTelemetry | 10.0.4 | PostgreSQL | Database tracing |
| Sentry.AspNetCore | 7.1.0 | MIT | Error reporting (D7) |
| AWSSDK.S3 | 4.1.4.3 | Apache-2.0 | S3 API for Spaces and the local S3 store. Checksum settings use "WHEN_REQUIRED" for S3-compatible stores (verify in Phase 4) |
| MailKit | 5.1.0 | MIT | SMTP to Mailpit locally and Postmark in the cloud |
| Microsoft.Extensions.Http.Resilience | — | — | **Not used** (Phase 2, 2A): the HIBP client makes its own two 1-second attempts, so no Polly types appear in our code; JwtBearer caches Google's keys (2B) |
| Newtonsoft.Json | 13.0.4 | MIT | Referenced directly so Hangfire.Core doesn't resolve the vulnerable 11.0.1 (Phase 2) |
| Microsoft.Bcl.Cryptography | 10.0.16 | MIT | Referenced directly so Microsoft.IdentityModel.Tokens 8.19.2 (from JwtBearer) doesn't resolve the vulnerable 10.0.2 (GHSA-jhxf-6qff-p2jg; 2B2 push 6) |

Test and tooling packages:

| Package | Version | License | Purpose |
|---|---|---|---|
| xunit.v3 | 4.0.4 | Apache-2.0 | Test framework. It runs on the Microsoft Testing Platform (`"test": {"runner": "Microsoft.Testing.Platform"}` in `global.json`): the .NET 10 SDK no longer runs it through VSTest, so Microsoft.NET.Test.Sdk and xunit.runner.visualstudio aren't used (Phase 1) |
| Shouldly | 4.3.0 | BSD-3-Clause | Assertions (chosen over AwesomeAssertions: smaller) |
| Testcontainers.PostgreSql | 4.17.0 | MIT | Real PostgreSQL 18 in integration tests |
| Testcontainers | 4.17.0 | MIT | Generic containers in integration tests: SeaweedFS and the built API image |
| Microsoft.AspNetCore.Mvc.Testing | 10.0.16 | MIT | In-memory API host |
| Microsoft.Extensions.TimeProvider.Testing | 10.11.1 | MIT | `FakeTimeProvider` |
| TngTech.ArchUnitNET.xUnitV3 | 0.13.5 | Apache-2.0 | Architecture tests (NetArchTest has had no release since 2021) |
| Respawn | — | — | **Not used** (Phase 2): each integration test gets its own new database instead |
| coverlet.MTP | 10.1.1 | MIT | Coverage and the ≥ 90% gate (`--coverlet-threshold`), on the testing platform. It replaces coverlet.collector and ReportGenerator (Phase 1). Microsoft's own coverage extension isn't used, because its license isn't permissive |
| dotnet-ef (local tool) | 10.0.15 | MIT | Migrations and bundles |
| nuget-license (local tool) | 4.0.19 | Apache-2.0 | License gate |

**Not used:** JsonSchema.Net 9.x moved to the Open Source Maintenance Fee EULA (checked in Phase 1). The
test-vector catalog test checks the `schema.json` rules itself.

### 4.3 Mobile (Flutter)

| Package | Version | License | Purpose |
|---|---|---|---|
| Flutter / Dart | 3.50.1 / 3.14.0 | BSD-3-Clause | SDK |
| material_ui | 1.12.0 | BSD-3-Clause | Material widgets, now a standalone package (since Flutter 3.47); our design system is built on it |
| flutter_riverpod / riverpod_annotation | 3.5.0 / 4.0.8 | MIT | State and dependency injection |
| riverpod_generator (dev) / riverpod_lint | 4.0.10 / 3.2.0 | MIT | Code generation and lints. riverpod_lint is an analyzer plugin, enabled under `plugins:` in `analysis_options.yaml`, not a pub dependency (Phase 1) |
| go_router | 18.2.0 | BSD-3-Clause | Routing, deep links |
| dio | 5.11.1 | MIT | HTTP |
| drift / drift_dev (dev) | 2.36.0 / 2.36.0 | MIT | Local database, migrations, FTS5 |
| sqlite3 | 3.9.2 | MIT | SQLite3MultipleCiphers through the build hook (D1); the SQLite3MultipleCiphers license is checked in the Phase 1 spike |
| freezed (dev) / freezed_annotation | 4.0.3 / 3.1.0 | MIT | Immutable models |
| json_serializable (dev) / json_annotation | — | — | **Not used** (Phase 1): swagger_parser 2.4.0 generates plain Dart codecs (`serializer: plain`), so DTOs need no serializer package. Hand-written models parse JSON by hand |
| build_runner (dev) | 2.17.1 | BSD-3-Clause | Code generation |
| swagger_parser (dev) | 2.4.0 | MIT | DTOs from OpenAPI (D6) |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause | Keystore-backed secrets (DB key, tokens, PIN hash) |
| local_auth | 3.0.2 | BSD-3-Clause | Biometrics |
| cryptography | 2.9.0 | Apache-2.0 | PIN hashing (PBKDF2-HMAC-SHA256); fallback backup encryption if D1 falls back |
| flutter_local_notifications | 23.0.4 | BSD-3-Clause | Local reminders |
| timezone / flutter_timezone | 0.11.2 / 5.1.1 | BSD-2-Clause / Apache-2.0 | Scheduling in the device time zone |
| workmanager | 0.10.10 | MIT | Hourly background sync |
| fl_chart | 1.3.2 | MIT | Charts |
| table_calendar | 3.3.0 | Apache-2.0 | Month calendar |
| intl (+ SDK flutter_localizations, gen-l10n) | 0.20.3 | BSD-3-Clause | Localization and number formatting |
| uuid | 4.7.0 | MIT | UUIDv7 and UUIDv5 |
| decimal | — | — | **Not used** (Phase 1): exact rates and rounding use the SDK's `BigInt`, as C# uses `BigInteger`, so no package is needed |
| meta | 1.19.0 (the version Flutter pins) | BSD-3-Clause | `@immutable` on the pure-Dart value types in `core/` without importing Flutter (Phase 1) |
| clock | 1.1.3 | Apache-2.0 | Injected clock |
| unorm_dart | 0.3.4 | MIT | Unicode NFKC for text normalization (§6.12); Dart's core library has no normalization |
| collection | 1.19.1 | BSD-3-Clause | Utilities |
| sentry_flutter | 10.8.0 | MIT | Crash reporting |
| posthog_flutter | — | — | **Not used** (2D, owner 2026-12-18, ADR-0004 amendment): the app sends to PostHog's capture v1 API with its own client in `lib/core/analytics` (dio, uuid, Drift). 6.5.1 (MIT) wasn't marked experimental, but no option strips the default device properties, and on Android it brings `posthog-android` as a version range, with okhttp, okio, gson and more, each to be checked by hand (ADR-0030) and mapped on Home |
| google_sign_in | 7.2.0 | BSD-3-Clause | Google sign-in through Credential Manager; its Android libraries are under the Android SDK License (ADR-0030) |
| package_info_plus / device_info_plus | 10.2.2 / 13.3.0 | BSD-3-Clause | App version (forced update), device name (sessions) |
| connectivity_plus | 7.3.2 | BSD-3-Clause | Wi-Fi-only attachment uploads |
| share_plus | 13.3.1 | BSD-3-Clause | Share sheet (CSV, backup) |
| receive_sharing_intent | 1.9.0 | Apache-2.0 | "Share to app" for receipts |
| path_provider | 2.1.6 | BSD-3-Clause | File locations |
| image_picker / flutter_image_compress | 1.2.4 / 2.5.1 | Apache-2.0+BSD-3-Clause / MIT | Camera and gallery; compression and metadata removal |
| file_picker | 13.4.1 | MIT | PDF receipts, backup restore |
| url_launcher | 6.3.3 | BSD-3-Clause | Legal and help links |
| in_app_review | 2.0.12 | MIT | Rate-app prompt (Phase 7) |
| flutter_lucide | 1.84.0 | MIT (Lucide icons: ISC) | The single icon set. Replaces Phosphor, whose Flutter package hasn't been released since 2024-05 |
| very_good_analysis (dev) | 11.1.0 | MIT | Strict lints |
| mocktail / fake_async (dev) | 1.0.5 / 1.3.3 | MIT / Apache-2.0 | Tests |
| flutter_launcher_icons (dev) | 0.14.4 | MIT | App icon (Phase 7) |

**Code-generation set (ADR-0014).** The pins above resolve together today with
`analyzer 14.7.0`, `build 5.0.0`, `source_gen 4.3.1` and `dart_style 3.1.x`:
- drift_dev: analyzer >=13 <15
- riverpod_generator: analyzer >=13 <15
- freezed: analyzer >=14 <15
- json_serializable: analyzer >=10 <15
- build_runner: analyzer >=14.3 <15, build 5.0.x

Phase 1 commits `pubspec.lock` and upgrades this set only as a whole.

**Material decoupling.** Flutter 3.47 moved Material into the `material_ui` package. Our code imports
`package:material_ui/material_ui.dart`. Any dependency that still imports `package:flutter/material.dart`
is bridged with `MaterialUiCompatibilityBridge` (verify in Phase 1 for fl_chart, table_calendar,
go_router and sentry_flutter).

**Fonts** (bundled, never downloaded at runtime; all OFL-1.1):
- The Latin family of the chosen direction (§12): Inter, IBM Plex Sans, or Source Sans 3.
- Noto Nastaliq Urdu.
- Noto Naskh Arabic, the fallback for dense screens (ADR-0015).

### 4.4 Infrastructure and CI tools

| Item | Version | License | Use |
|---|---|---|---|
| PostgreSQL | 18 (image `postgres:18.7`) | PostgreSQL | Local and Testcontainers; DO Managed PostgreSQL 18 in the cloud |
| Mailpit | `axllent/mailpit:v1.35.0` | MIT | Local email |
| SeaweedFS (S3 gateway) | `chrislusf/seaweedfs:4.57`, by digest | Apache-2.0 | Local object storage (ADR-0018). RustFS is the fallback. Runs as `weed mini` (one process); the keys come from `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` and the bucket from `S3_BUCKET`, so no config file holds credentials. `-s3.autoCreateBucket=false`, like Spaces |
| ASP.NET runtime image | `mcr.microsoft.com/dotnet/aspnet:10.0.16-noble-chiseled-extra`, by digest (10.0.15 until 2B2 push 2c: CVE-2026-136270 in its libc6) | MIT | API container and migration bundle (`backend/Dockerfile` targets `api` and `migrations`). Must be the **`-extra`** variant, which includes ICU and tzdata. The plain chiseled image runs in invariant-globalization mode, which breaks NFKC (norm-v1, §6.12) |
| .NET SDK image | `mcr.microsoft.com/dotnet/sdk:10.0.405-noble`, by digest (the SDK of the 10.0.16 release; 10.0.404 until 2B2 push 2c) | MIT | Build stage of `backend/Dockerfile` |
| Aspire dashboard (optional) | pinned in Phase 1 | MIT | Viewing OpenTelemetry data locally |
| gitleaks | 8.30.1 | MIT | Secret scanning of the whole history (GitHub's own secret scanning is paid for private repos) |
| OSV-Scanner | pinned in Phase 1 Part B | Apache-2.0 | `pubspec.lock` vulnerabilities |
| Trivy | 0.77.0 | Apache-2.0 | Container image scan: high and critical findings that have a fix fail the build |
| oasdiff | 1.41.0 | Apache-2.0 | OpenAPI breaking-change check. Supports OpenAPI 3.1 in beta; CI reads our 3.1 document with it. If that fails, the API emits 3.0 |
| very_good_cli | pinned in Phase 1 | MIT | Dart license check |
| Gradle Play Publisher | pinned in Phase 4 | Apache-2.0 | AAB upload to Play tracks (no Ruby or Fastlane in v1) |
| k6 | pinned in Phase 7 | AGPL-3.0 | Sync load test. A standalone tool that is never shipped or linked; listed for transparency |

GitHub Actions are pinned by commit SHA. Dependabot covers NuGet, pub, GitHub Actions and Docker.
CI downloads gitleaks, Trivy and oasdiff as release binaries and checks each against its published
SHA-256, instead of using their wrapper actions; Dependabot can't update these, so they're bumped by
hand.

**NFKC startup self-test.**
- The API project sets `InvariantGlobalization=false` explicitly.
- At startup, before Kestrel accepts requests, the API runs a few norm-v1 checks: `ﬁ` → `fi`, `ﻻ`
  (U+FEFB) → `لا`, and `ي` → `ی`.
- If any check fails, it logs one clear error and exits with a non-zero code. App Platform then keeps
  the previous deployment running, because the new one never becomes healthy.
- An integration test runs the same checks in the built container image.

## 5. Folder structure

```
/
├─ backend/
│  ├─ Kitaab.slnx · global.json · Directory.Build.props · Directory.Packages.props · dotnet-tools.json (the .NET 10 SDK's default location) · nuget.config
│  ├─ Dockerfile
│  ├─ src/
│  │  ├─ Kitaab.Domain/          SharedKernel/ (Money, Currency, Ids, LocalDates, Result, Errors)
│  │  │                          Books/ · Ledger/ (Accounts, Categories, Tags, Transactions, Templates,
│  │  │                          KeywordRules, Recurring, Budgets) · Sync/ (Merge, ChangeSet) · Identity/
│  │  ├─ Kitaab.Application/     <Module>/<Feature>/ (Command, Handler, Validator, Dto) · <Module>/Contracts/
│  │  ├─ Kitaab.Infrastructure/  Persistence/ (KitaabDbContext, Configurations/<Module>/, Migrations/)
│  │  │                          Storage/ (S3) · Email/ (Smtp, Templates/en, Templates/ur) · Jobs/ · Identity/
│  │  │                          Observability/ · Time/
│  │  └─ Kitaab.Api/             Program.cs · Endpoints/<Module>/ · Middleware/ · Problems/ · Admin/Cli/
│  └─ tests/
│     ├─ Kitaab.UnitTests/           Domain/ · Application/ · TestVectors/ (runs contracts/test-vectors)
│     ├─ Kitaab.IntegrationTests/    Api/ · Sync/Scenarios/ · Authorization/ (matrix) · Migrations/
│     └─ Kitaab.ArchitectureTests/
├─ mobile/
│  ├─ pubspec.yaml (name: kitaab) · analysis_options.yaml · build.yaml · l10n.yaml · swagger_parser.yaml
│  ├─ config/ dev.json · staging.json · prod.json (non-secret, for --dart-define-from-file)
│  ├─ lib/
│  │  ├─ main.dart · app/ (bootstrap, App widget, router, guards)
│  │  ├─ core/ money/ time/ ids/ text/ db/ sync/ api/ design_system/ l10n/ analytics/ crash/
│  │  │        config/ security/ notifications/ platform/ errors/
│  │  ├─ features/ onboarding/ auth/ books/ accounts/ categories/ tags/ transactions/ entry/ search/
│  │  │            attachments/ budgets/ recurring/ debts/ home/ calendar/ reports/ insights/ export/
│  │  │            backup/ settings/ sync_issues/ app_lock/ help/   (each: data/ domain/ presentation/)
│  │  └─ dev/gallery/ (component gallery, dev flavor only)
│  ├─ l10n/ app_en.arb · app_ur.arb
│  ├─ assets/ fonts/ · images/ · seed/ (categories.json, keywords.json, currencies.json)
│  ├─ drift_schemas/ (one snapshot per schema version, for migration tests)
│  ├─ test/ (mirrors lib/) · test/goldens/ · integration_test/
│  ├─ android/ (flavors dev/staging/prod, network security config, backup rules)
│  └─ ios/ (kept in the repo, not released in v1)
├─ contracts/
│  ├─ openapi.json (generated) · sync-protocol.md
│  └─ test-vectors/ schema.json · money/ · time/ · recurrence/ · ids/ · text/ · reports/ · budgets/
│                   sync/ · csv/ · quicktext/ · validation/ · auth/
├─ website/ index.html · privacy/ · terms/ · support/ · verify-email/ · reset-password/
│           .well-known/assetlinks.json · assets/
├─ infra/
│  ├─ docker-compose.yml · .env.example
│  └─ digitalocean/ app.staging.yaml · app.prod.yaml (Phase 7) · website.yaml
├─ docs/ SPEC.md · PLAN.md · PROGRESS.md · decisions/
├─ .github/ workflows/ (backend, mobile, website, security, release-android) · dependabot.yml
├─ .gitattributes · .gitignore · CLAUDE.md
```

## 6. Domain model and rules

### 6.1 Aggregates

An aggregate is versioned and synced as one unit (SPEC §9). Its children travel with it.

| Aggregate | Scope | Children (synced with the root) | ID | Notes |
|---|---|---|---|---|
| Book | its own book | — | UUIDv7 | Settings shared by members; currency locked once a transaction exists |
| BookMember | book | — | UUIDv7 (server) | Read-only on devices; only the owner exists in v1 |
| Account | book | — | UUIDv7 | Includes debt and credit-card fields |
| Category | book | — | UUIDv7; seeded: UUIDv5(bookId, `category:<systemKey>`) | One level of subcategories |
| Tag | book | — | UUIDv5(bookId, `tag:<norm(name)>`), derived at creation | ADR-0009 |
| KeywordRule | book | — | UUIDv5(bookId, `keyword:<norm(keyword)>`) | Learned from quick-text corrections |
| Template | book | tag set | UUIDv7 | |
| RecurringRule | book | tag set | UUIDv7 | Holds the transaction template and the schedule |
| Budget | book | category set; amounts keyed by `effectiveFrom` | UUIDv7 | |
| Transaction | book | tag set; attachments keyed by ID; split shares as one unit [v1.1] | UUIDv7; occurrence: UUIDv5(ruleId, `YYYY-MM-DD`) | |
| UserSettings | user | keyed maps | UUIDv5(userId, `user-settings`) | One per user |
| NotificationPreferences | user | keyed map by type | UUIDv5(userId, `notification-preferences`) | One per user |
| ConsentRecord | user | — | UUIDv7 | Append-only |
| BudgetAlertLog | user | — | UUIDv5(budgetId, `alert:<userId>:<periodStart>:<threshold>`) | Create-only |

- **Device-only**: sync queue, batches, cursors, sync issues, sync lease, local attachment files, FTS
  index, key-value settings, notification schedule, insight dismissals.
- **Server-only**: users, logins, sessions, refresh tokens, Data Protection keys, entitlements, sync
  scopes, applied changes, idempotency records, outbox, audit events, remote config, feedback, exports,
  currencies.

### 6.2 Money (SPEC §8.1)

- **`Money`** is an `amountMinor` plus an ISO 4217 code. C# uses `long`; Dart uses `int`. Construction
  rejects |amount| > 2^53 − 1.
- **Currency table.** Code, exponent, symbol and English name.
  - The source of truth is `contracts/reference/currencies.json`, 155 currencies. It's built from the
    ISO 4217 list (without funds, metals and test codes) and CLDR English names and narrow symbols, so
    PKR is `Rs`.
  - The server seeds `reference.currencies` from it by migration. The app bundles a byte-identical
    copy (`assets/seed/currencies.json`), and a test in each stack checks the copies match.
- **Arithmetic.**
  - Add and subtract are allowed only within one currency; anything else throws.
  - Integer multiplication is allowed.
  - There is no general division. Allocation replaces it.
- **Rounding.** `roundHalfAwayFromZero` is applied once, at the end of a calculation. C# always passes
  `MidpointRounding.AwayFromZero`; both stacks round exact ratios with the same integer rule
  (C# `BigInteger`, Dart `BigInt`).
- **Conversion.** `minor_to = round(minor_from × rate × 10^(exp_to − exp_from))`. Rates are exact
  decimals (stored scaled as C# `BigInteger` and Dart `BigInt`) and travel as strings with at most 10 decimal places.
  In v1 the rate is always `"1"`.
- **Allocation (largest remainder).**
  1. Each part `i` gets `floor(total × wᵢ / Σw)`.
  2. The leftover minor units go one each to the parts with the largest fractional remainders.
  3. Ties go to the lower index (member order).
  4. Negative totals: allocate |total|, then negate each part.
- **Display (Dart only).**
  - Grouping is international (`1,234,567`) or South Asian (`12,34,567`).
  - The symbol is `Rs`, `PKR` or `₨`.
  - Decimals can be turned off per currency (off for PKR by default). With decimals off, amounts are
    rounded half away from zero for display only; totals are always computed in minor units.
  - Digits are Western in both English and Urdu.
  - The layout is `[sign]symbol` + no-break space + number. The minus sign is U+2212 (`−Rs 340`).
    A `+` appears only where a screen asks for it, such as income.
  - The sign is decided after display rounding, so −0.49 shows as `Rs 0`.
  - Inside Urdu text the whole amount is wrapped in an LTR isolate (U+2066 … U+2069).
  - The exact rules are pinned by the `money.format` vectors.

### 6.3 Time (SPEC §8.2)

- **Instants** are UTC and always come from the injected clock: `TimeProvider` in C#,
  `package:clock` in Dart.
- **A transaction's date** is `local_date` (C# `DateOnly`, Dart `LocalDate`) plus an optional
  `local_time`, plus the `utc_offset_minutes` at entry (from −720 to +840). "Today" is the device's
  local date.
- **Month period** for start day `S` (1–31). For a date `D`:
  1. Let `clamp(S, m) = min(S, daysIn(m))`.
  2. Take the start as `clamp(S, month(D))`. If `D` is before that start, use `clamp(S, previous month)` instead.
  3. The period ends the day before the next period starts.
- **Week period** for start day `W` (1 = Monday … 7 = Sunday): `start = D − ((isoWeekday(D) − W + 7) mod 7)` days.
- **Year period**: the 12 month periods named January to December of one year.
- **Names** (ADR-0023). Each name comes with the period's date range, which includes the year when the
  range crosses a year boundary.
  - **Month**: decided by the day of the month on which the period starts.
    - Day 1–15: the month in which it starts.
    - Day 16–31: the following month. A December start rolls over to January of the next year.
    - Clamped start days (29–31 → 28–30) stay in the 16–31 group, so every month name is used exactly
      once.
    - Examples: start day 25 gives "December 2026 · 25 Nov – 24 Dec"; start day 10 gives
      "December 2026 · 10 Dec – 9 Jan 2027".
  - **Year**: named after the year of its month names. With start day 25, "2026" is 25 Dec 2025 –
    24 Dec 2026.
  - **Week**: no name; only the date range.
  - Names are for display only. Budget amounts, rollover and alert-log keys use the period's start date.
- **Calendar view** always uses calendar months (F21).

### 6.4 Transactions and their effects (F10, SPEC §8.4)

| Kind | Effect on `account` | Effect on `to_account` | Reports and budgets |
|---|---|---|---|
| expense | − amount | — | Expense in its category |
| income | + amount | — | Income in its category |
| income with `is_refund` | + amount | — | Not income; reduces the expense of its *expense* category |
| transfer | − (amount + fee) | + amount (+ `to_amount` when cross-currency, v1.1) | Excluded, except the fee, which is an expense in "Fees & charges" |
| adjustment | ± amount (`direction` = increase / decrease) | — | Excluded; category is "Balance adjustment" |
| any kind with status `pending` | none | none | Excluded until posted (unconfirmed bill occurrences) |

Validation:
- `amount_minor` is between 1 and 2^53 − 1.
- **Transfer**: `to_account` differs from `account`, both are in the same book, there's no category,
  and the fee is null or ≥ 0.
- **Expense and income** need a category of the matching kind; a refund needs an *expense* category.
- **Adjustment** needs a direction, and its category is the system "Balance adjustment".
- Limits: tags ≤ 10, note ≤ 500 characters, payee ≤ 100, attachments ≤ 5.
- Archived accounts and categories stay valid targets. History can be edited, but pickers hide them.

### 6.5 Accounts, credit cards, debts (F9, F17)

- **Sign.**
  - Asset types (`cash`, `bank`, `debit_card`, `e_wallet`, `savings`, `investment`, `receivable`): a
    positive balance means money held.
  - Liability types (`credit_card`, `loan`, `payable`): a negative balance means money owed.
  - `opening_balance_minor` is signed.
- **Balance at a date `T`**: `opening` (counted if `T ≥ opening_balance_date`) plus the effects of
  posted, non-deleted transactions with `local_date ≤ T`. The current balance is the balance at today,
  so future-dated entries count from their date.
- **Credit card.**
  - Outstanding = `max(0, −balance)`.
  - Available = `limit − outstanding`, shown as 0 or more, with an "over limit" badge.
  - Statement amount = `max(0, −balance at the last statement day)`.
  - A due reminder fires `reminder_days_before` the next `due_day`.
- **Debts.** One receivable or payable account per person (`counterparty_name`), with `due_date`,
  `reminder_days_before` and `settled_at`. Lending, borrowing and repayments are transfers (F17).
  When the balance reaches 0, the app offers "Mark settled".
- **Reconcile.** `delta = target − balance(today)`. If the delta isn't zero, an adjustment is recorded
  for `|delta|`, dated today, with the matching direction.
- **Archive.** The account is hidden from pickers and lists. Its balance and totals are unchanged.
  Archiving an account whose balance isn't zero shows a warning.

### 6.6 Recurrence (F18, D5)

**Rule fields:**
- `freq` (daily, weekly, monthly, yearly) and `interval_count` (≥ 1; "interval" below).
- `by_weekdays` (weekly; ISO 1–7, at least one).
- `month_day` (1–31) or `month_last_day` (monthly and yearly).
- `year_month` (1–12, yearly).
- `start_date` and `generate_from`.
- `end_type` (never, on_date, after_count) with `end_date` or `end_count`.
- `posting_mode` (auto, confirm), `is_variable_amount`, `reminder_days_before`, `paused_at`.
- The template fields of a transaction.

**Expansion**, all on local dates:

| Frequency | Rule |
|---|---|
| daily | `start + k × interval` days |
| weekly | Weeks are ISO weeks anchored on the week containing `start_date`. A week qualifies when `weekIndex mod interval = 0`; in it, the chosen weekdays on or after `start_date` |
| monthly | Months `start + k × interval`. The day is `clamp(month_day)`, or the last day. Each month is clamped from the *original* `month_day`, never from the previous result (31 Jan → 28/29 Feb → 31 Mar) |
| yearly | Same as monthly with `year_month`; 29 Feb → 28 Feb in non-leap years |

**End.** `on_date` is inclusive. `after_count` counts scheduled dates, including skipped ones.

**Generation.**
- When the app opens, and after sync, the device generates occurrences whose scheduled date falls in
  `[max(generate_from, today − 90 days), today]`, up to 100 per rule per run. The 90-day window stays
  inside the 180-day tombstone retention, so a skipped occurrence can never come back.
- An occurrence is a transaction: ID `UUIDv5(ruleId, "YYYY-MM-DD")` (scheduled date),
  `recurring_rule_id`, `occurrence_date`, `source = recurring`. Auto rules post it; confirm-first rules
  (bills) create it as `pending`.
- Upcoming bills for the next 30 days are calculated, not stored.

**Editing.**
- **Skip**: the occurrence is created as a tombstone.
- **Edit one occurrence**: an ordinary edit of that transaction.
- **Edit the rule**: `generate_from = today`. Only future occurrences change; existing ones are left alone.
- **Pause** sets `paused_at` (nothing is generated). **Resume** clears it and sets `generate_from = today`.
- **Variable-amount rules must be confirm-first** (§2.4). "Mark paid" posts the occurrence with the
  amount the user enters.

### 6.7 Budgets (F16)

- **Scope.** `overall` covers all expense categories. `categories` covers the listed categories, and a
  parent includes its subcategories. The system "Fees & charges" category counts when it's in scope.
- **Amount for period P**: the latest `budget_amounts` entry with `effective_from ≤ P.start`. If there's
  none, the budget isn't active in P.
- **Spent(P)** = in-scope posted expenses + in-scope fees − in-scope refunds, over `local_date ∈ P`.
- **Rollover.** `carry(first period) = 0`. `available(P) = amount(P) + carry(P)`. For later periods,
  `carry(P)` depends on the setting:
  - `none` → 0
  - `unspent` → `max(0, available(P−1) − spent(P−1))`
  - `unspent_and_overspent` → `available(P−1) − spent(P−1)`
- **Pace.** `expected = available × elapsedDays / totalDays`, where elapsed days include today. The
  budget is "ahead of pace" when `spent > expected`.
- **Per day.** `max(0, available − spent) / daysLeftIncludingToday`, rounded down to the minor unit:
  "You can spend Rs X per day".
- **Alerts.**
  - Thresholds default to 80 and 100; each may be 1–200.
  - An alert fires when `spent ≥ threshold% × available` and the user's `BudgetAlertLog` has no entry
    for that budget, period start and threshold.
  - Firing creates the entry, which then syncs to the user's other devices.
  - It's evaluated after local writes and after sync applies changes. A rare duplicate across devices
    is accepted (F16).

### 6.8 Report rules (SPEC §8.4, F22)

- **Income(P)** = non-refund income.
- **Expense(P)** = expenses + transfer fees − refunds. Refunds are subtracted from their own category.
- **Excluded**: transfer amounts, adjustments, pending entries, deleted entries. Debt movements are
  transfers, so they're excluded automatically.
- **Net worth(T)** is the sum of balances at T for accounts with `include_in_totals`. It's shown as
  assets, liabilities (as positive "owed") and the net figure.
- **Category charts** roll children up into their parent. The top 6 are shown, the rest grouped as
  "Other". Payee reports use `normalized_payee`.
- Every chart has a table view. Everything is computed on the device. The same rules are shared test
  vectors (`reports/`) so the server can reuse them for the v1.1 AI tools.

### 6.9 Seeded categories (F12)

Each seeded category has a system key, a localized name (the user can rename it, which stores a custom
`name`) and a Lucide icon. **The Urdu names are machine-drafted** and need native review
(PROGRESS.md tracks them).

| System key | English | Urdu (draft) | Icon |
|---|---|---|---|
| `expense.groceries` | Groceries | سودا سلف | `shopping-basket` |
| `expense.groceries.kiryana` | Kiryana | کریانہ | `store` |
| `expense.groceries.sabzi` | Sabzi & fruit | سبزی اور پھل | `carrot` |
| `expense.groceries.dairy` | Milk & dairy | دودھ اور ڈیری | `milk` |
| `expense.groceries.meat` | Meat | گوشت | `beef` |
| `expense.food` | Food & dining | کھانا پینا | `utensils` |
| `expense.food.restaurants` | Restaurants | ریسٹورنٹ | `utensils-crossed` |
| `expense.food.chai` | Chai & snacks | چائے اور اسنیکس | `coffee` |
| `expense.food.delivery` | Food delivery | فوڈ ڈیلیوری | `bike` |
| `expense.transport` | Fuel & transport | پیٹرول اور ٹرانسپورٹ | `car` |
| `expense.transport.fuel` | Petrol | پیٹرول | `fuel` |
| `expense.transport.ride` | Ride-hailing | آن لائن رائیڈ | `car-taxi-front` |
| `expense.transport.public` | Public transport | پبلک ٹرانسپورٹ | `bus` |
| `expense.transport.maintenance` | Vehicle maintenance | گاڑی کی مرمت | `wrench` |
| `expense.telecom` | Mobile load & internet | موبائل لوڈ اور انٹرنیٹ | `smartphone` |
| `expense.telecom.load` | Mobile load & packages | موبائل لوڈ اور پیکجز | `signal` |
| `expense.telecom.internet` | Home internet | گھر کا انٹرنیٹ | `wifi` |
| `expense.utilities` | Utility bills | یوٹیلٹی بل | `receipt` |
| `expense.utilities.electricity` | Electricity | بجلی | `zap` |
| `expense.utilities.gas` | Gas | گیس | `flame` |
| `expense.utilities.water` | Water | پانی | `droplet` |
| `expense.rent` | Rent | کرایہ | `house` |
| `expense.education` | School fees & education | اسکول فیس اور تعلیم | `graduation-cap` |
| `expense.health` | Health & medicine | صحت اور دوائیں | `heart-pulse` |
| `expense.shopping` | Clothes & shopping | کپڑے اور خریداری | `shirt` |
| `expense.family` | Family | خاندان | `users` |
| `expense.gifts` | Gifts & weddings | تحفے اور شادیاں | `gift` |
| `expense.charity` | Charity | خیرات | `hand-heart` |
| `expense.charity.sadqa` | Sadqa | صدقہ | `hand-heart` |
| `expense.charity.zakat` | Zakat | زکوٰۃ | `hand-coins` |
| `expense.domestic_help` | Domestic help | گھریلو ملازم | `brush-cleaning` |
| `expense.committee` | Committee payments | کمیٹی | `users-round` |
| `expense.personal_care` | Personal care | ذاتی نگہداشت | `sparkles` |
| `expense.entertainment` | Entertainment | تفریح | `clapperboard` |
| `expense.travel` | Travel | سفر و سیاحت | `plane` |
| `expense.fees` (system) | Fees & charges | فیس اور چارجز | `percent` |
| `expense.uncategorized` (system) | Uncategorized | متفرق | `circle-help` |
| `income.salary` | Salary | تنخواہ | `briefcase` |
| `income.business` | Business | کاروبار | `building-2` |
| `income.freelance` | Freelance | فری لانس | `laptop` |
| `income.gifts` | Gifts | تحفے | `gift` |
| `income.profit` | Profit / interest | منافع | `trending-up` |
| `income.uncategorized` (system) | Other income | دیگر آمدن | `circle-help` |
| `system.adjustment` (system, kind `system`) | Balance adjustment | بیلنس ایڈجسٹمنٹ | `scale` |

System categories can't be deleted. Icon names are checked against `flutter_lucide` in Phase 4.

### 6.10 Quick-text parser (F11)

The parser runs on the device, is rule-based, and **always shows the result for confirmation**.

- **Amount.** Digits, with optional grouping commas and decimals. Eastern Arabic-Indic digits
  (`۰–۹`) are accepted. Multipliers:
  - `k` → 1,000
  - `hazar` / `hazaar` / `ہزار` → 1,000
  - `lakh` / `lac` / `لاکھ` → 100,000
  - `crore` / `کروڑ` → 10,000,000

  Examples: `1.2 lakh` → Rs 120,000; `5 hazar` → Rs 5,000; `150k` → Rs 150,000.
- **Kind.** Income keywords (`salary`, `tankhwah`, `تنخواہ`, `received`, `mila`) select income;
  otherwise it's an expense.
- **Category and account.** Matched against the book's keyword rules first, then the seeded keywords
  (English, Roman Urdu, Urdu script, in `assets/seed/keywords.json`), then account names. For example:
  `chai` → Chai & snacks, `doodh` → Milk & dairy, `bijli` → Electricity, `kiraya` → Rent,
  `jazzcash` → the JazzCash account. Matching compares normalized text (§6.12).
- **Date.** `aaj` / `today` / `آج` = today. `kal` / `yesterday` / `کل` = yesterday (for past
  expenses "kal" means yesterday). `parson` / `پرسوں` = two days ago.
- **Note.** The leftover words.
- **Learning.** When the user changes the parsed category, the app upserts a `KeywordRule`
  (normalized keyword → category), which is stored per book and synced.
- **Measurement.** Results report `full`, `partial` or `none` for analytics (§14). Behavior is pinned
  by the `quicktext/` test vectors.

### 6.11 Shared validation rules (SPEC §8.10)

Written once, as `contracts/test-vectors/validation/*.json`. The C# validators (authoritative) and the
Dart validators (instant feedback) both run them.

| Field | Rule | Error code |
|---|---|---|
| Any money amount | Integer, 1 ≤ x ≤ 2^53 − 1 (opening balance may be negative, \|x\| ≤ 2^53 − 1) | `validation_amount_out_of_range` |
| Names (account, category, book, budget, template) | 1–100 characters after trimming | `validation_length` |
| Tag name | 1–50 characters; no `,` | `validation_length`, `validation_invalid_characters` |
| Note / payee | ≤ 500 / ≤ 100 characters | `validation_length` |
| Tags per transaction / attachments per transaction | ≤ 10 / ≤ 5 | `validation_too_many` |
| Category depth | parent's `parent_id` must be null | `validation_category_depth` |
| Category kind | must match the transaction kind (a refund uses an expense category) | `validation_category_kind_mismatch` |
| Transfer | accounts differ and are in the same book | `validation_transfer_same_account` |
| Any reference | the target exists in the same book (it may be deleted or archived) | `validation_invalid_reference` |
| Book currency | can't change once the book has a transaction | `validation_book_currency_locked` |
| Month / week start | 1–31 / 1–7 | `validation_out_of_range` |
| Budget threshold | 1–200, at most 5 per budget | `validation_out_of_range` |
| Recurrence | interval 1–365; weekly needs ≥ 1 weekday; variable amount ⇒ confirm-first | `validation_recurrence_invalid` |
| Dates | `local_date` within 1970-01-01 … 2100-12-31 | `validation_out_of_range` |
| Password | 10–128 characters; not common; not breached | `password_too_short`, `password_too_long`, `password_common`, `password_breached` |

### 6.12 IDs and text normalization (ADR-0009)

- **IDs.** New rows get client-generated UUIDv7 (C# `Guid.CreateVersion7()`; Dart `uuid`).
- **Deterministic IDs** are UUIDv5 (RFC 9562, SHA-1) with the namespaces in §6.1:
  - Names are UTF-8 strings: `<kind>:<key>`.
  - UUIDs inside names use lowercase hyphenated text.
  - C# needs a hand-written UUIDv5 that writes RFC byte order; `Guid`'s internal layout is mixed-endian.
  - The `ids/` test vectors pin both implementations.
- **`norm-v1`** is used for tag names, keywords and payees. It is **frozen**, because IDs depend on it.
  The steps, in order:
  1. Unicode NFKC (C# `string.Normalize(FormKC)`, which needs ICU, so the API image includes ICU;
     Dart `unorm_dart`).
  2. Remove U+200B, U+FEFF and U+00AD. ZWNJ and ZWJ are kept.
  3. Map Arabic letter variants to Urdu forms: ي and ى → ی, ك → ک, ه → ہ.
  4. Remove Arabic diacritics (U+064B–U+065F, U+0670).
  5. Lowercase with locale-independent rules: the Unicode **simple** case mapping, code point by code
     point. So `İ` → `i`, and every `Σ` → `σ` (no final-sigma form).
  6. Trim, and collapse whitespace runs to one space. Whitespace means the Unicode White_Space
     characters.
  7. For tags only: remove one leading `#`, then trim again. So `# Food` and `#Food` both become `food`.

  Steps 5–7 were made precise while writing the `text.normalize` vectors in Phase 1, before any code
  depended on them. The owner approved them on 2026-12-02.

## 7. PostgreSQL schema

One database, with one schema per module. All names are snake_case. Every timestamp is `timestamptz`
(UTC). Money is `bigint` minor units with the range check from §6.11. `deleted_at` marks a tombstone.
Unique indexes ignore deleted rows (SPEC §8.6).

```sql
-- "SYNC COLUMNS": every synced aggregate root has these.
version      integer     not null default 1,      -- +1 per applied change; optimistic concurrency
change_seq   bigint      not null,                -- from sync.scopes; unique within the scope
created_at   timestamptz not null,                -- client-reported, clamped to <= server now + 5 min
created_by   uuid        null,                    -- user id; null = system
updated_at   timestamptz not null,                -- server time of the last applied change
updated_by   uuid        null,
deleted_at   timestamptz null,
deleted_by   uuid        null,
source       text        not null default 'manual'
             check (source in ('manual','template','recurring','notification','sms','import','ai','system')),
device_id    uuid        null

-- reference
create table reference.currencies (code char(3) primary key, exponent smallint not null check (exponent between 0 and 4),
  symbol text not null, name text not null);

-- identity (ASP.NET Core Identity via IdentityUserContext<User, Guid>; names mapped to snake_case)
create table identity.users (id uuid primary key, email text not null, normalized_email text not null unique,
  email_confirmed boolean not null default false, password_hash text null, security_stamp text not null,
  concurrency_stamp text not null, lockout_end timestamptz null, lockout_enabled boolean not null default true,
  access_failed_count integer not null default 0, locale text not null default 'en' check (locale in ('en','ur')),
  password_unconfirmed boolean not null,            -- true while the password was set without proof of the inbox (§10.2)
  created_at timestamptz not null, last_sign_in_at timestamptz null,
  deactivated_at timestamptz null, purge_after timestamptz null);
-- identity.user_logins / user_tokens / user_claims: standard Identity tables
create table identity.sessions (id uuid primary key, user_id uuid not null references identity.users(id) on delete cascade,
  device_id uuid not null, device_name text not null, platform text not null, app_version text not null,
  created_at timestamptz not null, last_seen_at timestamptz not null, revoked_at timestamptz null,
  revoke_reason text null check (revoke_reason in ('signed_out','replaced','expired',            -- ended normally
                                                   'user_revoked','refresh_reuse','password_reset','account_deactivated',
                                                   'password_changed','reauth_failed','email_reverted')),   -- 2B
  reauth_failures integer not null default 0,       -- wrong re-auth passwords since the last success (ADR-0028)
  check ((revoked_at is null) = (revoke_reason is null)));
-- 2B: identity.user_logins gains inbox_proven boolean not null default false (§10.2 "Inbox proof of links")
-- 2B: one pending email change per account; the link is bound to the security stamp and the new address
create table identity.email_change_requests (id uuid primary key, user_id uuid not null unique references identity.users(id) on delete cascade,
  new_email text not null, new_normalized_email text not null, created_at timestamptz not null, expires_at timestamptz not null);
-- 2B: confirmed changes kept 7 days for the old address's revert link, bound to revert_stamp (random per change),
-- not to the security stamp, so a later password change can't kill the owner's way back (ADR-0029)
create table identity.email_changes (id uuid primary key, user_id uuid not null references identity.users(id) on delete cascade,
  old_email text not null, old_normalized_email text not null, revert_stamp text not null,
  changed_at timestamptz not null, expires_at timestamptz not null);
-- 2B: each reauthToken's jti once used (single use, ADR-0028); deleted after expiry
create table identity.used_reauth_tokens (jti uuid primary key, session_id uuid not null references identity.sessions(id) on delete cascade,
  used_at timestamptz not null, expires_at timestamptz not null);
-- Only sessions that are active or ended normally let their device skip the login delay (§10.2).
create unique index ux_sessions_active_device on identity.sessions (user_id, device_id) where revoked_at is null;
create table identity.refresh_tokens (id uuid primary key, session_id uuid not null references identity.sessions(id) on delete cascade,
  token_hash bytea not null unique,                 -- SHA-256 of the 256-bit random token
  created_at timestamptz not null, expires_at timestamptz not null,   -- 90-day idle expiry
  consumed_at timestamptz null, successor_id uuid null,
  successor_protected text null,                    -- successor token, Data-Protected, kept 60 s only (ADR-0012)
  revoked_at timestamptz null);
create table identity.data_protection_keys (id serial primary key, friendly_name text null, xml text null);
create table identity.audit_events (id bigserial primary key, occurred_at timestamptz not null,
  actor_type text not null check (actor_type in ('user','system','admin')), actor_id uuid null,
  event_type text not null, target_type text null, target_id uuid null,
  details jsonb not null default '{}'::jsonb,       -- never PII: ids, enums, counts only
  correlation_id text null);
create index ix_audit_actor on identity.audit_events (actor_id, occurred_at);
-- Progressive login delay (§10.2), keyed by the normalized email's HMAC-SHA256 (a server secret key),
-- never by account, so an unknown email is delayed exactly like a known one (owner, Phase 2 plan).
create table identity.login_throttle (email_hash bytea primary key, failures integer not null check (failures > 0),
  last_failure_at timestamptz not null);

-- books
create table books.books (id uuid primary key, type text not null check (type in ('personal','team','split')),
  name text not null, currency_code char(3) not null references reference.currencies(code),
  month_start_day smallint not null default 1 check (month_start_day between 1 and 31),
  week_start_day smallint not null default 1 check (week_start_day between 1 and 7),
  owner_user_id uuid not null references identity.users(id),
  archived_at timestamptz null, deletion_requested_at timestamptz null, purge_after timestamptz null,
  /* SYNC COLUMNS */);
create table books.book_members (id uuid primary key, book_id uuid not null references books.books(id) on delete cascade,
  user_id uuid null references identity.users(id),  -- null = placeholder member [later]
  display_name text null, role text not null check (role in ('owner','editor','viewer')),
  status text not null check (status in ('active','removed','left')), joined_at timestamptz not null,
  ended_at timestamptz null, /* SYNC COLUMNS */);
create unique index ux_members_active on books.book_members (book_id, user_id) where status = 'active' and user_id is not null;
create unique index ux_members_one_owner on books.book_members (book_id) where role = 'owner' and status = 'active';

-- sync
create table sync.scopes (scope_id uuid primary key, scope_type text not null check (scope_type in ('book','user')),
  last_seq bigint not null default 0, purged_through_seq bigint not null default 0, created_at timestamptz not null);
create table sync.applied_changes (change_id uuid primary key, scope_id uuid not null, user_id uuid not null,
  result jsonb not null, applied_at timestamptz not null);                      -- kept 30 days
create table sync.idempotency_records (user_id uuid not null, key text not null, request_hash bytea not null,
  status_code smallint not null, response jsonb not null, created_at timestamptz not null,
  primary key (user_id, key));                                                 -- kept 7 days

-- ledger (book-scoped). Every table has book_id uuid not null references books.books(id).
-- Aggregate roots also have SYNC COLUMNS and a unique index (book_id, change_seq).
-- Children (transaction_tags, transaction_split_shares, budget_amounts) have neither; a change to a child
-- bumps its root's version and change_seq.
create table ledger.accounts (id uuid primary key, book_id uuid not null, name text not null,
  type text not null check (type in ('cash','bank','debit_card','credit_card','e_wallet','savings','investment',
                                      'loan','receivable','payable')),
  currency_code char(3) not null references reference.currencies(code),
  opening_balance_minor bigint not null default 0, opening_balance_date date not null,
  icon text not null, color text not null, group_name text null, include_in_totals boolean not null default true,
  archived_at timestamptz null, sort_order integer not null default 0,
  credit_limit_minor bigint null check (credit_limit_minor >= 0),
  statement_day smallint null check (statement_day between 1 and 31), due_day smallint null check (due_day between 1 and 31),
  counterparty_name text null, due_date date null, reminder_days_before smallint null check (reminder_days_before between 0 and 30),
  settled_at timestamptz null, /* SYNC COLUMNS */);
create table ledger.categories (id uuid primary key, book_id uuid not null,
  kind text not null check (kind in ('expense','income','system')),
  parent_id uuid null references ledger.categories(id), system_key text null, name text null,  -- null name = localized seed name
  icon text not null, color text not null, sort_order integer not null default 0, hidden boolean not null default false,
  archived_at timestamptz null, is_protected boolean not null default false, merged_into_id uuid null references ledger.categories(id),
  /* SYNC COLUMNS */);
create unique index ux_categories_system_key on ledger.categories (book_id, system_key) where system_key is not null and deleted_at is null;
create table ledger.tags (id uuid primary key, book_id uuid not null, name text not null, normalized_name text not null,
  merged_into_id uuid null references ledger.tags(id), /* SYNC COLUMNS */);
create index ix_tags_name on ledger.tags (book_id, normalized_name);               -- not unique (ADR-0009)
create table ledger.keyword_rules (id uuid primary key, book_id uuid not null, keyword text not null,
  normalized_keyword text not null, category_id uuid not null references ledger.categories(id),
  account_id uuid null references ledger.accounts(id), hit_count integer not null default 0, /* SYNC COLUMNS */);
create unique index ux_keyword_rules on ledger.keyword_rules (book_id, normalized_keyword) where deleted_at is null;
create table ledger.templates (id uuid primary key, book_id uuid not null, name text not null,
  kind text not null, account_id uuid not null references ledger.accounts(id), to_account_id uuid null references ledger.accounts(id),
  amount_minor bigint null, category_id uuid null references ledger.categories(id), payee text null, note text null,
  tag_ids uuid[] not null default '{}', sort_order integer not null default 0, /* SYNC COLUMNS */);
create table ledger.recurring_rules (id uuid primary key, book_id uuid not null, name text null,
  kind text not null, account_id uuid not null references ledger.accounts(id), to_account_id uuid null references ledger.accounts(id),
  amount_minor bigint null, is_variable_amount boolean not null default false,
  category_id uuid null references ledger.categories(id), payee text null, note text null, tag_ids uuid[] not null default '{}',
  freq text not null check (freq in ('daily','weekly','monthly','yearly')),
  interval_count smallint not null check (interval_count between 1 and 365),
  by_weekdays smallint[] null, month_day smallint null check (month_day between 1 and 31), month_last_day boolean not null default false,
  year_month smallint null check (year_month between 1 and 12), start_date date not null, generate_from date not null,
  end_type text not null check (end_type in ('never','on_date','after_count')), end_date date null, end_count integer null,
  posting_mode text not null check (posting_mode in ('auto','confirm')),
  reminder_days_before smallint null, paused_at timestamptz null,
  check (not is_variable_amount or posting_mode = 'confirm'), /* SYNC COLUMNS */);
create table ledger.transactions (id uuid primary key, book_id uuid not null,
  kind text not null check (kind in ('expense','income','transfer','adjustment')),
  status text not null default 'posted' check (status in ('posted','pending')),
  account_id uuid not null references ledger.accounts(id), to_account_id uuid null references ledger.accounts(id),
  amount_minor bigint not null check (amount_minor between 1 and 9007199254740991),
  currency_code char(3) not null references reference.currencies(code),
  to_amount_minor bigint null,                                   -- [v1.1] cross-currency transfers
  rate_to_book numeric(30,10) not null default 1, rate_date date null,
  original_amount_minor bigint null, original_currency_code char(3) null,   -- [v1.1] foreign spending
  fee_minor bigint null check (fee_minor >= 0),
  category_id uuid null references ledger.categories(id), is_refund boolean not null default false,
  adjustment_direction text null check (adjustment_direction in ('increase','decrease')),
  local_date date not null, local_time time null, utc_offset_minutes smallint not null,
  note text null, payee text null, normalized_payee text null,
  external_ref text null, recurring_rule_id uuid null references ledger.recurring_rules(id), occurrence_date date null,
  template_id uuid null references ledger.templates(id),
  split_method text null check (split_method in ('equal','exact','shares','percent')),  -- [v1.1]
  check (kind <> 'transfer' or (to_account_id is not null and to_account_id <> account_id and category_id is null)),
  check (kind <> 'adjustment' or adjustment_direction is not null),
  check (kind in ('transfer','adjustment') or category_id is not null),
  /* SYNC COLUMNS */);
create index ix_tx_date on ledger.transactions (book_id, local_date);
create index ix_tx_account on ledger.transactions (book_id, account_id, local_date);
create index ix_tx_to_account on ledger.transactions (book_id, to_account_id) where to_account_id is not null;
create unique index ux_tx_external on ledger.transactions (book_id, source, external_ref) where external_ref is not null and deleted_at is null;
create index ix_tx_occurrence on ledger.transactions (recurring_rule_id, occurrence_date) where recurring_rule_id is not null;
create table ledger.transaction_tags (transaction_id uuid not null references ledger.transactions(id) on delete cascade,
  tag_id uuid not null references ledger.tags(id), book_id uuid not null, primary key (transaction_id, tag_id));
create index ix_tx_tags_tag on ledger.transaction_tags (book_id, tag_id);
create table ledger.transaction_split_shares (                 -- [v1.1] created now, unused in v1
  transaction_id uuid not null references ledger.transactions(id) on delete cascade,
  book_member_id uuid not null references books.book_members(id), book_id uuid not null,
  paid_minor bigint not null default 0, owed_minor bigint not null default 0, shares integer null, percent_bp integer null,
  primary key (transaction_id, book_member_id));
create table ledger.budgets (id uuid primary key, book_id uuid not null, name text not null,
  period text not null check (period in ('weekly','monthly','yearly')), scope text not null check (scope in ('overall','categories')),
  category_ids uuid[] not null default '{}',
  rollover text not null check (rollover in ('none','unspent','unspent_and_overspent')),
  alert_thresholds smallint[] not null default '{80,100}', start_date date not null, archived_at timestamptz null,
  /* SYNC COLUMNS */);
create table ledger.budget_amounts (budget_id uuid not null references ledger.budgets(id) on delete cascade,
  effective_from date not null, amount_minor bigint not null check (amount_minor between 0 and 9007199254740991),
  primary key (budget_id, effective_from));

-- attachments (children of the transaction aggregate: no change_seq of their own; changes bump the transaction)
create table attachments.attachments (id uuid primary key, book_id uuid not null, transaction_id uuid not null references ledger.transactions(id),
  content_type text not null check (content_type in ('image/jpeg','image/webp','application/pdf')),
  size_bytes integer not null check (size_bytes between 1 and 10485760), sha256 bytea not null,
  width integer null, height integer null, page_count integer null, storage_key text not null unique,
  upload_status text not null default 'pending' check (upload_status in ('pending','available','rejected','missing')),
  uploaded_at timestamptz null, rejected_reason text null,
  created_at timestamptz not null, created_by uuid null, deleted_at timestamptz null);
create index ix_attachments_tx on attachments.attachments (transaction_id);

-- userdata (user-scoped synced rows; scope = user id; every table: user_id uuid not null + SYNC COLUMNS
--           + unique index (user_id, change_seq))
create table userdata.user_settings (id uuid primary key, user_id uuid not null unique,
  language text not null default 'en', theme text not null default 'system',
  number_grouping text not null default 'international' check (number_grouping in ('international','south_asian')),
  currency_display text not null default 'rs' check (currency_display in ('rs','code','symbol')),
  decimals_by_currency jsonb not null default '{}'::jsonb,       -- keyed map: {"PKR": false}
  date_format text not null default 'dmy', default_account_by_book jsonb not null default '{}'::jsonb,
  /* SYNC COLUMNS */);
create table userdata.notification_preferences (id uuid primary key, user_id uuid not null unique,
  types jsonb not null default '{}'::jsonb,                    -- keyed map: {"bill_reminder": {"enabled": true}}
  quiet_hours_start time null, quiet_hours_end time null, /* SYNC COLUMNS */);
create table userdata.consent_records (id uuid primary key, user_id uuid not null,
  feature text not null check (feature in ('analytics','ai','notification_access','sms_access')),
  granted boolean not null, policy_version text not null, recorded_at timestamptz not null, /* SYNC COLUMNS */);
create table userdata.budget_alert_log (id uuid primary key, user_id uuid not null, book_id uuid not null,
  budget_id uuid not null, period_start date not null, threshold smallint not null, fired_at timestamptz not null,
  /* SYNC COLUMNS */);

-- entitlements (2B: migration AccountAndEntitlements seeds 'free' as the only, default plan, with no
-- feature keys in v1 (owner, 2B plan Q5), and gives every existing account a user_plans row)
create table entitlements.plans (code text primary key, name text not null, is_default boolean not null default false);
create unique index ux_plans_default on entitlements.plans (is_default) where is_default;
create table entitlements.plan_features (plan_code text not null references entitlements.plans(code), feature_key text not null,
  enabled boolean not null, quota integer null, primary key (plan_code, feature_key));
create table entitlements.user_plans (user_id uuid primary key references identity.users(id) on delete cascade,
  plan_code text not null references entitlements.plans(code), source text not null check (source in ('default','grant','subscription')),
  starts_at timestamptz not null, ends_at timestamptz null);

-- notifications
create table notifications.outbox_messages (id uuid primary key, type text not null, payload jsonb not null,
  created_at timestamptz not null, available_at timestamptz not null, attempts integer not null default 0,
  last_error text null, processed_at timestamptz null);
create index ix_outbox_pending on notifications.outbox_messages (available_at) where processed_at is null;

-- admin
create table admin.remote_config (key text primary key, value jsonb not null, updated_at timestamptz not null, updated_by text not null);
create table admin.feedback (id uuid primary key, user_id uuid null, message text not null check (length(message) <= 2000),
  diagnostics jsonb null, app_version text not null, created_at timestamptz not null, handled_at timestamptz null);
create table admin.exports (id uuid primary key, user_id uuid not null,
  status text not null check (status in ('queued','running','ready','failed','expired')),
  storage_key text null, created_at timestamptz not null, ready_at timestamptz null, expires_at timestamptz null);
-- hangfire: schema owned by Hangfire.PostgreSql
```

**Retention jobs** (SPEC §14):

| Data | Rule |
|---|---|
| Tombstones (`deleted_at` older than 180 days) | Purged when nothing live references them; `purged_through_seq` is raised |
| `sync.applied_changes` | 30 days |
| `sync.idempotency_records` | 7 days |
| Processed outbox rows | 7 days |
| Expired refresh tokens | 30 days after expiry |
| `identity.login_throttle` | 24 hours after the last failure |
| Exports | Files deleted 72 hours after `ready_at` |
| Feedback | 12 months |
| Audit events | 12 months (ADR-0020) |
| `identity.email_change_requests` | Deleted once expired (24 hours) |
| `identity.email_changes` | Deleted once expired (7 days); an expired record no longer reserves its old address or reverts anything |
| `identity.used_reauth_tokens` | Deleted after the token's `exp` (5 minutes) |
| Deleted accounts | Purged at `purge_after` (30 days) by the daily `account-purge` job (03:30 UTC, no arguments), one transaction per account (2B2). The account's audit events are found by `actor_id`, `target_id` and `details->>'user_id'` and get one new UUID per account (a v7, PLAN §6.12: its time part is the purge time) in those columns and anywhere in `details`; no mapping is kept (ADR-0020). Its outbox rows, the login-throttle rows of its current and old addresses, and its email-change rows are deleted, then the user with the cascade. Database backups keep the data for up to 60 days (ADR-0013) |
| Deleted books | Purged at `purge_after` (30 days) |

## 8. Drift schema (device)

**Synced tables** mirror §7, with the same column names in snake_case (Drift generates camelCase
getters), with these differences:
- No `change_seq`; the device keeps one cursor per scope instead.
- `version` is called `server_version`; 0 means the row has never been synced.
- `transaction_tags` is a real local table, used for filtering and search.
- `tag_ids` / `category_ids` on templates, rules and budgets are stored as JSON text through a type converter.
- Keyed maps (`decimals_by_currency`, `types`, budget amounts) are stored the same way as the server.

**Device-only tables:**

```
sync_queue        change_id TEXT PK (UUIDv7), scope_type, scope_id, entity, entity_id, op (create|update|delete|restore),
                  base_version INT NULL, fields_json TEXT ({field: {base, new}}), collections_json TEXT
                  ({field: {add: [], remove: []} | {set: {key: {base, new}}}}), created_at, batch_id NULL,
                  attempts INT, last_error_code NULL
                  INDEX (scope_id, created_at); INDEX (entity, entity_id)
sync_batches      batch_id TEXT PK, scope_id, idempotency_key, created_at, sent_at NULL,
                  status (open|sent|done|failed)
sync_cursors      scope_id TEXT PK, scope_type, last_seq INT, last_pull_at, full_resync_required BOOL
sync_issues       id TEXT PK, scope_id, entity, entity_id, kind (field_conflict|deleted|rejected|purged|revoked_book),
                  field NULL, mine_json, theirs_json NULL, error_code NULL, created_at, resolved_at NULL, resolution NULL
sync_lease        id INT PK CHECK (id = 1), holder TEXT, expires_at   -- foreground and background sync never overlap
local_files       attachment_id TEXT PK, local_path, state (queued|uploading|uploaded|failed|remote_only|downloaded),
                  bytes INT, wifi_only BOOL, attempts INT, last_error NULL
kv_settings       key TEXT PK, value TEXT                             -- device-local settings (list below)
notification_schedule  id INT PK, kind, ref_id, fire_at              -- to cancel and reschedule
insight_dismissals     insight_key TEXT PK, dismissed_at
transactions_fts  FTS5 (note, payee, tags, category, account), contentless-delete
                  (content='', contentless_delete=1), tokenizer 'unicode61 remove_diacritics 2',
                  rowid = transactions.rowid; holds norm-v1 text; written in the same local transaction
                  as the transaction row
```

**Keeping `transactions_fts` in step.** A plain contentless table (`content=''`) doesn't support UPDATE
or DELETE; it would need the FTS5 `'delete'` command with the exact old values. So the table uses
`contentless_delete=1` (SQLite 3.43.0 or later; checked in the Phase 1 spike, ADR-0002):
- **Create** (locally or pulled by sync): `INSERT` with the transaction's rowid.
- **Edit**: one `UPDATE … SET` that supplies **all five** columns, which the table requires; or `INSERT
  OR REPLACE`.
- **Delete, tombstone or purge**: `DELETE … WHERE rowid = ?`.
- **Renaming** an account, category or tag rewrites the affected rows in the same local transaction.
- Column values can't be read back from the table. Search joins `transactions_fts.rowid` to
  `transactions.rowid`.
- FTS5 removes deleted entries lazily (tombstones that automerge cleans up). After bulk operations such
  as a restore or a large sync, the app runs `INSERT INTO transactions_fts(transactions_fts)
  VALUES('optimize')`.
- A Drift test edits and deletes a transaction, and checks that the old words no longer match.

**Device-local settings** (never synced):
- Security: app-lock mode and timeout, screenshot blocking, PIN reset with the screen lock
  (`app_lock.pin_reset_with_screen_lock`, ADR-0024).
- Privacy: privacy mode.
- Telemetry: crash reporting on/off, analytics consent state, analytics install ID, install date.
- Sync: Wi-Fi-only uploads.
- Housekeeping: onboarding state, last backup date, guest identity.

The PIN hash, database key and tokens live in `flutter_secure_storage`, never in the database.

**Indexes** (in addition to the primary keys):

| Table | Indexes |
|---|---|
| transactions | `(book_id, local_date)`, `(book_id, account_id, local_date)`, `(book_id, to_account_id)`, `(book_id, category_id, local_date)`, `(book_id, status)`, `(recurring_rule_id, occurrence_date)` |
| transaction_tags | `(tag_id)` |
| categories | `(book_id, parent_id)` |
| accounts | `(book_id, archived_at)` |

**Migrations.**
- `schemaVersion` starts at 1.
- Each released schema is snapshotted with drift_dev into `mobile/drift_schemas/` (Drift's
  `make-migrations` workflow; verify the exact command in Phase 1).
- Generated tests migrate every old snapshot to the current one, on an empty database and on one with data.

**Encryption and key handling (D1, ADR-0002).**
1. On first launch, generate 32 random bytes and store them in `flutter_secure_storage`
   (Android Keystore).
2. Open the database with SQLite3MultipleCiphers and `PRAGMA key` set to the raw key. Then check
   `PRAGMA cipher` so a plain, unencrypted build can never be used by mistake.
3. `android:dataExtractionRules` / `fullBackupContent` exclude the database directory and the
   secure-storage preferences from cloud backup and device transfer.
4. If the database file exists but the key is missing or doesn't open it:
   - **Signed in**: move the unreadable file aside, create a new database, run a full resync, and show
     "Restored from your account".
   - **Guest**: keep the file, and offer "Restore from a backup file" (F31) or "Start fresh"
     (with a confirmation).
   - An unreadable database is never silently deleted.

**Size.** About 10,000 transactions take about 5–10 MB on disk (measured in Phase 4).

## 9. Sync (summary; the full protocol is `contracts/sync-protocol.md`)

- **Scopes.** One change stream per book and one per user, each with its own `change_seq` counter
  (`sync.scopes`).
- **Ordering.**
  - `SyncWriter` assigns sequence numbers under a per-scope row lock held until commit, so sequence
    order equals commit order.
  - Timestamps are never used as cursors.
  - `purged_through_seq` marks how far tombstones have been purged.
- **Pull.** `GET …/changes?after=&limit=` (default 500, maximum 1,000) returns whole aggregates,
  tombstones included, plus `nextSeq` and `hasMore`. If `after < purged_through_seq`, the server
  returns `410 sync_cursor_expired`, and the device pushes its pending changes and then does a full
  resync.
- **Push.**
  - At most 500 changes per batch, at most 2 MB after decompression.
  - Every batch carries an `Idempotency-Key`, and every change a `changeId`.
  - An update sends only the fields that changed, as `{base, new}`, plus collection operations.
- **Merge.**
  - Three-way, field by field. Where a field conflicts, the server's value wins and the device's value
    goes to the Sync issues inbox.
  - Delete beats edit.
  - Generated rows are pushed with their generated values as `base`.
  - Collections: sets merge as adds and removes, keyed maps merge per key, and split shares merge as
    one unit (ADR-0010).
  - The merged aggregate must pass validation, or the change is rejected.
- **Results**, per change: `applied`, `merged`, `conflict` (with the server's values) or `rejected`
  (with a code).
- **Access.** A device deletes a book's local data only on `book_access_revoked` that `GET /v1/books`
  confirms (ADR-0011).
- **Triggers.**
  - App open, return to foreground, 3 s after a local write, after each push, hourly through
    WorkManager, and "Sync now".
  - On errors, back off exponentially with jitter, up to 1 hour.
- **Transfer.**
  - Responses are gzip-compressed; push bodies are sent as `Content-Encoding: gzip`.
  - Initial sync runs page by page with a progress bar.
  - Target: a year of data (about 4,000 transactions) in 2 MB or less, compressed.

## 10. API

### 10.1 Conventions

- **Base URL**: `https://api.<domain>/v1` (staging: `https://api.staging.<domain>/v1`). JSON is
  camelCase. Unknown request fields are rejected, and numbers must be JSON numbers (`"12345"` is
  rejected; Phase 1). **Response schemas stay open** in `openapi.json`: the server may add response
  fields at any time, and the app ignores fields it doesn't know (the generated DTOs keep them in
  `additionalProperties`). Request schemas stay closed (Phase 1, `OpenResponseSchemas`).
- **Data formats.**
  - Money is `{ "amountMinor": 12345, "currency": "PKR" }`.
  - Rates are decimal strings.
  - Instants are ISO 8601 UTC (`2026-12-02T10:15:30Z`). Transaction dates are local `YYYY-MM-DD`.
- **Headers.**
  - `Authorization: Bearer <access token>`.
  - `X-Device-Id`, `X-App-Version`, `X-Platform: android` on every app request.
  - `X-Sync-Protocol: 1` on sync calls, and `Idempotency-Key` on pushes.
  - `Accept-Language: en|ur` (email language).
  - `X-Correlation-Id` is echoed back.
- **Errors** are ProblemDetails (RFC 9457):
  - `type` (`https://api.<domain>/problems/<code>`), `title`, `status`, `detail`, `instance`.
  - **`code`**, stable and machine-readable (§10.5).
  - `correlationId`.
  - For validation errors, `errors: { "<field>": ["<code>", …] }`.
- **Version.** If `X-App-Version` is below the remote-config minimum, the server returns
  `426 app_version_unsupported` and the app shows the forced-update screen.
- **Documentation.**
  - `openapi.json` is generated at build time into `contracts/`.
  - Scalar UI is available outside production.
  - CI fails on a breaking change unless the PR is labelled `api-breaking` and has an ADR.

### 10.2 Authentication design (F2, SPEC §13)

**Tokens.**
- **Access token**: a JWT signed with **ES256**, with a `kid` header, valid for **15 min**.
  - Claims: `sub` (user ID), `sid` (session ID), `iat`, `exp`, `jti`, `iss`, `aud`.
  - Signing keys are PEM values in secrets. Several keys can be active at once, which allows rotation.
- **Refresh token**: 256 random bits, base64url-encoded.
  - Only its SHA-256 hash is stored.
  - It's bound to the session and its `device_id`, and expires after 90 days without use.
- **Rotation**: each use returns a new pair.
- **Grace window (ADR-0012)**: if the *previous* token is presented again within 60 s from the *same
  device*, the server returns the *same* successor. The successor is kept Data-Protected for those
  60 s, then erased.
- **Reuse after the window**, or from a different device, revokes the session
  (`auth_refresh_reuse_detected`) and is audited. The previous token returns the same successor only
  while that successor is unused; otherwise it's a reuse (ADR-0012 clarifications).
- **Lifetimes** (owner, 2A design review, 2026-12-06): access token 15 min (clock skew 30 s); refresh
  token 90 days without use, its expiry being min(now + 90 days, the session's start + 365 days) on
  sign-in and on every rotation (owner, 2A review item 7); **absolute session lifetime 365 days**, after which refresh fails and the
  user signs in again (local data kept). The kept successor is erased within about 2 minutes; the grace
  itself is exactly 60 s.
- **Access token**: header `alg ES256`, `kid`, `typ at+jwt`; claims `iss`, `aud`, `sub`, `sid`, `iat`,
  `nbf`, `exp`, `jti`, and nothing else (no email, name or device). Only ES256 is accepted. Every
  authenticated request also checks its session row: revoked → `401 auth_session_revoked`, deactivated
  account → `401 auth_account_deactivated`.
- **Signing keys**: `Jwt:SigningKeys[]` (`Kid`, P-256 private key PEM) and `Jwt:ActiveKid`; tokens are
  checked against every listed key. Rotation: add the new key and deploy; make it active and deploy;
  remove the old one after 15 min plus the skew. Dev keys go straight into user secrets through
  `admin generate-signing-key`, which prints only the key ID; tests generate keys in memory; CI's compose
  job generates one in the job; staging and production use App Platform encrypted variables. Never
  committed (gitleaks, plus a test for PEM private-key headers in tracked files).

**Email-link tokens** (verify, email change, password reset). Generated when the email is sent and never
stored: the outbox row holds only the user ID and the message type. Each token is Data-Protected (one
purpose per kind) and holds the user ID, the kind, an expiry from the injected `TimeProvider`, and a
binding: SHA-256 of the security stamp and the address it was sent to, compared in constant time. A
successful use rotates the security stamp in the same transaction, so every token is single-use (and
using one link ends that user's other outstanding links). Lifetimes: **verify 24 h, email change 24 h,
reset 1 h**. Invalid, expired and used tokens get the same `400 validation_failed` with
`token: ["token_invalid"]`.

**Data Protection keys** live in `identity.data_protection_keys`, and their XML is encrypted with an
X.509 certificate (`ProtectKeysWithCertificate`; previous certificates stay listed to read older keys).
The PFX and its password come from the secret store; in development from user secrets through
`admin generate-dp-certificate`, which prints only the thumbprint; tests and CI generate one per run.
Outside Development and Testing, the API doesn't start without it. Losing them breaks only in-flight
email links (24 h at most) and grace copies (60 s).

**How Identity is used** (Phase 2, 2A): ASP.NET Core Identity's user model and tables
(`IdentityUserContext<User, Guid>`, in the `identity` schema) and its password hasher. The handlers write
through EF Core in one transaction per command, not through `UserManager`, which saves on its own: the
outbox and audit rows must commit with the change that causes them. `SignInManager` isn't used (it's for
cookies).

**Passwords.**
- Identity's PBKDF2 hasher (V3: HMAC-SHA512, 128-bit salt, 256-bit subkey; checked in the .NET 10 source)
  with `IterationCount = 210,000`; hashes with fewer iterations are rehashed at the next sign-in.
- **NFKC first** (owner, 2A design review): the password is normalized with NFKC before the length
  check, the common-list and HIBP checks and hashing. Length is counted in code points (runes) after
  normalizing, never UTF-16 units; nothing is trimmed. So the same password typed as composed or
  decomposed characters is the same password, and `ﷺ` (U+FDFA) counts as the 18 letters NFKC expands it
  to. **The app's password field (2C) follows the same rule.**
- 10–128 code points, with no composition rules.
- Rejected if on a bundled common-password list (SecLists `100k-most-used-passwords-NCSC.txt`, MIT; source
  and hash in PROGRESS), or if found in the Have I Been Pwned k-anonymity range API. Only 5 hex characters
  of the SHA-1 hash leave the server, with `Add-Padding: true`; a 2 s timeout and one retry. If HIBP is
  unavailable, the check fails open, and a warning (`hibp_unavailable`, nothing about the password) and a
  metric are recorded. The HIBP client has no request logging and no trace spans, so the 5-character
  prefix appears nowhere.
- **CPU**: every hash and verification (including the dummy one for unknown emails) goes through one
  concurrency limit, so a burst can't starve other requests. A request that can't get a slot within a
  short wait gets `429 rate_limited` with `Retry-After`. One hash's time at 210,000 iterations is measured
  in CI (PROGRESS) and again on staging (Phase 4).

**No account enumeration.** Register, resend-verification, forgot-password and email-change always
return `202`. If an account already exists, its owner gets an email instead. Register checks the password
for everyone and hashes it in every case (discarding the hash when the address already has an account);
login always runs exactly one PBKDF2 check (a fixed dummy hash when there's no account or no password).
The remaining difference, one small outbox insert on resend and forgot (about 1 ms), was accepted by the
owner (2A design review). When the address already has an **unverified** account, its owner gets a
**finish_sign_up** email carrying a password-reset link (1 hour), not a verify link: whoever registered
first can't keep the account by having the real owner verify it (owner, 2A review item 1). A brand-new
account and `/email/resend` still get the normal verify link.

**Register, then sign in** (owner, 2C plan, 2026-12-12): registering an address and then signing in with the
password just chosen shows whether the address was new: a new account signs in, an existing one doesn't (its
password is a different one). This has been true at the API since 2A; 2C's automatic sign-in after sign-up
doesn't add it. It's accepted, and limited by the register email limit (5 an hour per IP, 3 an hour per address,
§10.4) and the login delays. The app's text after a failed automatic sign-in stays neutral ("Check your email"),
and it never says whether the address had an account.

**Unconfirmed passwords** (owner, 2A review item 10). `identity.users.password_unconfirmed` is true when a
password is set while the address is unverified (registration). It becomes false when a password is set
through an emailed link (reset, or finish_sign_up), and when a verify is made with a valid access token
for the same account (the app, signed in, opening the link: proof that the inbox's owner also holds a
session for that password). A verify without such a token (the website, the app signed out or signed in
as someone else) verifies the address and leaves the flag true; an invalid or expired token on
`/email/verify` counts as no token, never a 401. **The 2B rule**: Google linking to an existing account
with `password_unconfirmed = true` is refused with the same `409 auth_link_requires_verification` plus the
reset email, exactly as for an unverified account. **The app (2C) opens verify links while signed in**, so
most users never meet this.

**Failed logins.**
- A per-IP rate limit, plus a progressive delay per email: from the 5th failure, `2^(n−4)` s up to 60 s.
- **Attempts are claimed atomically before the password check** (owner, 2A review item 2): one SQL
  statement upserts the row, raising the count (or restarting at 1 when the row is older than 24 h), but
  only if the wait has passed or the device is known, and returns the new state; no row back is a 429 with
  `Retry-After`. A correct password deletes the row. So parallel guesses can't all slip past the wait,
  and none is lost. The statement's delay expression is the Domain rule in SQL; a test checks they agree
  for every count.
- **Order** (item 3): short reads, then a hashing slot (a request turned away by the hashing limit never
  counts as an attempt), then the claim (commits on its own), then PBKDF2 with no transaction or
  connection held, then a short write transaction. Reset hashes before its transaction too, and checks
  the link again with the account row locked (`FOR UPDATE`) inside it, so a link works once even when
  used twice at once.
- There's no hard lockout, which would let anyone lock a victim out.
- **The delay is keyed by the email, not the account** (`identity.login_throttle`, §7): the HMAC-SHA256 of
  the normalized email under the `Identity:EmailHashKey` secret, the failure count and the last failure's
  time. Every failure counts, including an unknown email or an account without a password; the count
  restarts after 24 h without a failure; a success deletes the row. During a delay the answer is `429
  rate_limited` with `Retry-After`, the password isn't checked and the count doesn't rise.
- **A device that has a session for this account skips the delay** (owner, 2A design review), so one wrong
  attempt a minute from elsewhere can't keep the real user waiting. It still counts against the per-IP
  limit. Only sessions that are active or ended normally count (signed out, expired, replaced by a new
  sign-in on the same device); sessions revoked from the sessions list, by refresh-reuse detection, by a
  password reset or by account deactivation don't, so a stolen phone whose session was revoked gets the
  delay. For every other caller, known and unknown emails behave the same.
- **One email normalization** is used for the account lookup, the throttle hash and the per-email rate
  limit, and a test checks they agree: NFC, then upper-case invariant (what Identity's default
  normalizer does). Addresses with surrounding spaces are rejected as invalid, not trimmed.

**Google sign-in.**
- The app gets an ID token from `google_sign_in` (Credential Manager). The server validates it against
  Google's OpenID configuration: `iss`, `aud` (our web client ID), `exp`, and `email_verified = true`.
- **Validation in detail** (2B, owner-approved design; `GoogleIdTokens.cs`):
  - RS256 only, with a key from Google's published key set named by the token's `kid`. `alg: none`, HS256
    (including HS256 "signed" with the public key) and other algorithms are refused.
  - `iss` is `https://accounts.google.com` or `accounts.google.com` (Google documents both). `aud` is
    `Google:WebClientId`. `azp` must be one of `Google:AndroidClientIds`, and a missing `azp` is refused.
    Google's pages don't say what `azp` holds in the Credential Manager flow, so this was checked
    on the phone in 2C (2026-12-14): the real token passed, and the rule stayed as it is.
  - `exp`, `nbf` and `iat` are checked against the injected clock with 30 s of skew.
  - A `sub` and a valid `email` are required. `email_verified` must be JSON `true` or the string `"true"`:
    Google's documentation shows both.
  - Every failure is `401 auth_social_token_invalid`. The reason goes to a metric
    (`kitaab.google.token_rejected`, labelled with a fixed reason), never with the token.
- **Keys**: a small cache of our own on the injected clock, not IdentityModel's `ConfigurationManager`.
  In 8.19.2, `ConfigurationManager.RequestRefresh` only starts a background refresh once keys exist
  (unless a process-wide AppContext switch is set), so "refresh, then retry" would retry with the old
  keys (checked in the package's XML docs). The cache still uses IdentityModel to fetch and parse the
  documents. It works like this:
  - It refreshes every 12 h.
  - A token naming an unknown key forces one refresh, at most once every 5 minutes.
  - A failed refresh keeps the last good keys.
  - With none since start, the answer is `503 auth_provider_unavailable` with `Retry-After: 30`, and Google
    is tried again at most every 30 s.
- **No nonce in v1**: the token is bound to our `aud` and `azp`, lives at most about an hour, travels only
  in a TLS request body and is never logged (tested). A server nonce (Credential Manager's `setNonce`) is
  the upgrade path.
- **Configuration**: `Google:WebClientId` and `Google:AndroidClientIds` are empty until the dev clients
  exist (before 2C), never filled with made-up values. While they're empty, the endpoint answers 503. Startup
  logs it as information in Development and Testing, and as a warning elsewhere. Staging and production
  will require them (Phase 4).
- **Authority** (owner's review of 2B1 push 2, 2026-12-07). Google's "Verify the Google ID token" page:
  Google is authoritative for an address only for Gmail and for a Google Workspace account (`hd` set).
  Otherwise `email_verified` may only mean Google verified the address when the Google account was made,
  and the inbox may have changed hands since. **Google is authoritative** (`GoogleAuthority`) when the
  domain after the last `@` of the normalized address is exactly `gmail.com` or `googlemail.com`, or when
  the token's `hd` is a non-empty string equal to that domain. Both comparisons ignore case. Subdomains
  (`mail.company.com` with `hd: company.com`), look-alikes and a non-string `hd` aren't authoritative.
- Account linking is by Google's `sub` in `identity.user_logins`, never by the address alone (2B). In
  order:

| Situation | Result |
|---|---|
| The `sub` is already linked | Sign in to that account, even if Google's address now belongs to another account (that one isn't touched) |
| …and that account is deactivated | `401 auth_account_deactivated` |
| No account has the address | Create it: no password, `password_unconfirmed = false`, the default plan, `isNewAccount = true`, no new-sign-in email for its first session. **Verified and the link inbox-proven only when Google is authoritative.** Otherwise unverified, the link unproven, and the `verify_email_in_app` email |
| **Google isn't authoritative for the address** (an account has it) | **`409 auth_link_requires_sign_in`, nothing sent, whatever that account's state** (deactivated, linked to another Google account, unverified): the answer says nothing about the account to someone who may only have held the address once (owner's review of push 2b). The owner links Google while signed in, after a password re-auth (`POST /v1/me/google`) |
| Authoritative, and the address's account is deactivated | `401 auth_account_deactivated` |
| Authoritative, and the address's account is linked to a different Google account | `409 auth_provider_conflict`, nothing sent. One Google identity per account |
| Authoritative, but the account is unverified or its password unconfirmed | `409 auth_link_requires_verification` and the password-reset email (3 an hour per address; SPEC F2, 2A review item 10). Resetting verifies the address and revokes old sessions, after which Google links |
| Authoritative, verified, password confirmed | Link (inbox-proven) and sign in; the security email "Google sign-in was added" |

  A race on the address, the login or the device's session is retried once, then answered
  `409 auth_sign_in_conflict`. Both 409s tell the Google account's holder that an account exists for an
  address Google once verified for them; that's accepted, as for 2A's `auth_link_requires_verification`.
- **Inbox proof of links** (`identity.user_logins.inbox_proven`, default false). A link is proven when its
  holder showed control of the account's inbox:

| How the link was made | `inbox_proven` |
|---|---|
| Google sign-up, or the automatic link, where Google is authoritative for the account's address | true |
| Google sign-up without authority | false |
| `POST /v1/me/google` (push 3) | true only when the Google account's address **equals** the account's address **and** Google is authoritative for it; otherwise false |
| A verify **signed in to the same account**, when the account **has no password** (2A's rule, narrowed in push 4) | sets the account's links to true. With a password, the session may have come from the password and proves nothing about a link's holder, so nothing changes |
| A signed-out (website) verify | changes nothing |
| **A confirmed email change** (owner's review of push 3) | removes the unproven links and sets **every remaining link to false**: any proof was for the old address. Never sets one to true, not even when the confirm carries the same account's access token (that clears `password_unconfirmed` only) |

  `inbox_proven` means the link's holder proved control of the account's **current** address. Nothing
  else ever sets it to true: Google sign-in by `sub` never touches the link, `POST /v1/me/google` refuses
  an account that already has Google, and the automatic link never runs for a linked `sub`.

  **Proving the inbox through an emailed link removes every link of the account that isn't proven**:
  password reset and finish sign-up, in the same transaction.
  The reset also ends every session, so whoever linked without the inbox is out of both. A password
  change from a signed-in session (`/v1/me/password`, push 3) removes them too, because someone who
  linked their own Google account with a stolen session and the password must not survive the owner
  changing it. Its response names the removed link; the app warns first (2C).

  **The cost to an honest user** (accepted by the owner, 2026-12-07): after they change their address,
  their own Google sign-in is removed at their next password reset or password change, even when the new
  address is that Google account's own Gmail. The password-change answer names it
  (`removedSignInMethods`), the 2C app warns before the change as for a password change, and Google can
  be added again from Settings (then proven again if it's the account's own address with authority).
- **Changing the address** (2B1 push 4; ADR-0029):
  - `POST /v1/me/email {newEmail}` (signed in, verified, `change_email`) always answers 202.
    - **The pending request is written in every case** (`identity.email_change_requests`, one per account,
      24 h; a newer one replaces it). So an older request's link dies whether the new address is free or
      not, and nothing the caller can see depends on it (owner's review of push 4, finding 2).
    - A free address gets `email_change_verify` with the confirm link (page `/confirm-email`), bound to the
      stamp and the new address.
    - A taken address (an account has it, any state) gets no link, so the request can never be confirmed,
      and that account's owner gets `email_change_address_taken`.
    - An address reserved for another account's revert (below) counts as taken, and that account isn't told.
    - Either way the current address gets `email_change_requested`, naming **the address typed** (the
      request's): if it wasn't you, reset your password now (that rotates the stamp and cancels the change).
    - The outbox payload carries IDs only: the request's, and, for the holder's email, the holder's user ID.
  - `POST /v1/me/email/confirm {userId, token}` (anonymous; the website or the app), under the account's
    row lock:
    - the new address (verified), a new stamp, the request deleted
    - the Google-link rule above
    - the change recorded for 7 days (`identity.email_changes`, with a random `revert_stamp`)
    - `email_changed` to the **old** address, naming the new one, with the revert link (page `/revert-email`)
    - No session is ended. An address taken or reserved by another account in the meantime is `409
      email_address_taken`, and the request goes.
  - `POST /v1/me/email/revert {userId, token}` (anonymous; 7 days). The link is bound to the change's
    `revert_stamp` and the old address, never to the account's stamp, so a later password change can't
    kill it. Using it:
    - restores the old address (verified) and rotates the stamp
    - removes the password and every Google link
    - ends every session (`email_reverted`)
    - deletes the account's change records and any pending request
    - sends a password-reset link to the restored address, which is then the only way in
    - The old address is reserved, so it can't have been taken (below). `409 email_address_taken` remains
      only as a guard.
  - **The old address is reserved for the revert** (owner's review of push 4, finding 1). Without this,
    whoever changed the address could register the old one (registration creates an account at once), or
    sign up with Google using it, and the owner's revert would answer 409. While a change record is
    unexpired, whatever the account's state (2B2's deletion cancel relies on it), its old address belongs
    to that account:
    - **Register** with it: the same 202 and timing as any address (the password is checked and hashed
      first), and nothing is created or sent.
    - **Google sign-in** where no account has it but it's reserved: `409 auth_link_requires_sign_in`,
      whatever Google's authority. A `sub` that's already linked signs in first, as always.
    - **Another account's email change** to it counts as taken (no link; the reserving account isn't
      told), and its confirm is `409 email_address_taken` if the address became reserved after the request.
    - The account itself may change back to its own reserved address.
  - Looked up by `ix_email_changes_old_normalized_email`. Register, Google sign-in (every path), the
    confirm and the revert take a per-address transaction lock (`pg_advisory_xact_lock` on a hash of the
    normalized address, in sorted order). That way a register can't slip in between a confirm's check and
    its commit and take the old address the moment the confirm releases it.
  - **One lock order**: the address locks first, then the account row lock (`FOR UPDATE`), never the
    other way round, so two transactions can't deadlock. Google sign-in locks Google's address before it
    even looks up the `sub`, so two first sign-ins with one Google account run one after the other and the
    second finds the first's link. The confirm and the revert read the account's address (and the request
    or change record) without a lock, take the address locks, lock the row, and answer `token_invalid` if
    the address, the request or the record changed meanwhile.
- **Signed-out verify of an account made through Google without authority** (owner's review item 6). An
  account that is unverified and has an unproven link is verified only from the signed-in app. A website
  verify answers `400 validation_failed` with `token: ["verify_requires_sign_in"]`, and changes nothing
  (not even the stamp), so the same link still works in the app. Otherwise the inbox's current owner,
  clicking an email they didn't ask for, would unlock the verified-only actions (changing the email,
  adding a password, export, linking) for whoever holds that Google account. Its verify email says the
  link works only in the app (`verify_email_in_app`), and so does `/email/resend` for it.
- **Accepted risk** (owner, 2026-12-07): an unverified account, including a Google sign-up without
  authority, can be taken over by whoever controls its inbox, through Forgot password, as in 2A. That's
  by design: the inbox is the account's recovery. The app's "verify your email" banner (2C) says so: until
  the address is confirmed, anyone with access to that inbox can reset the password and take the account.

**Re-authentication** (2B1 push 3; ADR-0028).
- Needed for: add or change password, change email, delete account, link and unlink Google; later, delete
  book and export data.
- `POST /v1/auth/reauth {purpose, password}` or `{purpose, googleIdToken}` (exactly one) returns a
  5-minute `reauthToken`. Purposes: `change_password`, `change_email`, `delete_account`, `link_google`
  (password only: the Google account isn't linked yet), `unlink_google`. Later phases add `delete_book`
  and `export`.
- **The token**: an ES256 JWT from the access-token key ring, header `typ: reauth+jwt`, with claims `iss`,
  `aud`, `sub`, `sid`, `purpose`, `jti`, `iat`, `nbf`, `exp` (+5 min). It's read with no skew.
  - Bound to the caller's user and session, and to its purpose.
  - Single-use: its `jti` goes into `identity.used_reauth_tokens` in the transaction of the action it
    authorizes. A parallel second use waits on the row, then gets 403. The filter also refuses a `jti`
    that's already there, so a used token is refused before the body or the work, whatever they are (2B1
    push 5: a used token had reached the handler, which answered 204 for an unlink with nothing linked,
    409 for a second link, or 400 for a bad body).
  - Sent only in the `X-Reauth-Token` header (documented in OpenAPI), read by an endpoint filter.
  - Never accepted as an access token (they require `at+jwt`), and an access token is never accepted as a
    reauthToken (no `reauth+jwt`, no purpose).
  - Missing, expired, another session's or user's, another purpose's, used or tampered → `403
    auth_reauth_required`. The check order is 401 (token, session, account) → 403
    `auth_email_not_verified` → 403 `auth_reauth_required` → the body's 400s → the work. One exception,
    from ASP.NET Core: a body that doesn't bind at all (not JSON, a wrong type, or a field the endpoint
    doesn't have, which the API's JSON settings refuse) is a 400 before any endpoint filter, whatever the
    reauthToken. It says nothing about the token.
- **A wrong password** follows sign-in's order and atomic claim on the account's address, **without the
  known-device exemption**: every caller has a session, so the exemption would remove the delay exactly
  in the stolen-session case. During the delay, 429.
  - Wrong passwords also count on the session (`identity.sessions.reauth_failures`, raised in the write
    transaction). The fifth ends the session (`reauth_failed`, a revocation, so that device then gets the
    login delay too) with `401 auth_session_revoked`; before that, `401 auth_invalid_credentials`.
  - A success clears the session's count and the address's delay.
  - An account without a password runs the dummy check and counts the same.
- **Google re-auth** needs the token's `sub` linked to the caller's account, and counts toward neither. No
  authority rule applies: it never looks anything up by address.

**Changing the password and linking Google while signed in** (2B1 push 3):
- `POST /v1/me/password` (signed in, verified, `change_password`) adds or changes the password under the
  registration policy. It hashes before its transaction, then:
  - sets the hash and a new stamp (every outstanding email link dies)
  - ends every other session (`password_changed`)
  - removes the account's Google links that aren't inbox-proven
  - sends `password_changed` or `password_added`
  - answers `200 {removedSignInMethods: [{provider, displayName, inboxProven}]}`, so the app can say which Google
    sign-in went (`displayName` is the Google account's address, stored with the link; `inboxProven` is
    always false here)
  - leaves `password_unconfirmed` as it was
- `POST /v1/me/google {idToken}` (signed in, verified, `link_google`, so a password re-auth) links the
  Google account. It's refused while the password is unconfirmed (`409 auth_link_requires_verification`
  and the reset email), and with `409 auth_provider_conflict` when either side is already linked. The
  link is inbox-proven only for the account's own address with authority. It sends `google_linked`.
- `DELETE /v1/me/google` (signed in, `unlink_google`, password or Google re-auth) removes Google, only
  while a password remains (`409 auth_last_sign_in_method` otherwise). It also **ends every other
  session** (`user_revoked`): it's the "if it wasn't you" step of `google_linked`, and the other Google
  account may have signed in already. It sends `google_unlinked` and writes an audit event. Without a
  Google link it changes nothing.

**Deleting the account** (2B2; F37, ADR-0020, ADR-0029).
- `DELETE /v1/me` (signed in, `delete_account` re-auth; verification not required), in one transaction under the
  row lock: `deactivated_at` now and `purge_after` 30 days on, a new stamp (every outstanding link dies, a previous
  deletion's restore link too), every session ended (`account_deactivated`), the pending email-change request
  deleted. The confirmed changes (`email_changes`) are **kept**: they reserve the old address, and their revert
  cancels the deletion. The `account_deletion_scheduled` email names the purge date and the device that deleted
  it, and carries the "Keep my account" link (page `/restore-account`).
- **"Keep my account"** (`POST /v1/auth/account/restore`): a `RestoreAccount` link bound to the stamp and the
  address, expiring exactly at `purge_after`, created only for a deactivated account (the ordinary link path
  refuses deactivated accounts). The token is checked first (every refusal is the one `token_invalid`), then the
  password policy and HIBP, the hash with nothing open, and a short transaction that checks again under the row
  lock: no longer deactivated, the password set through the link (the address verified, the password confirmed),
  the unproven Google links removed, the login delay cleared, `email_changes` kept, `account_restored` sent.
- **The revert cancels a deletion**: until `purge_after`, the email-change revert also works on a deactivated
  account; it does what it always does and also reactivates it, sending `account_deletion_cancelled` (with the
  1-hour reset link) instead of the plain reset link. So whoever changed the address and deleted the account
  can't keep it with the "Keep my account" link that went to them; in either order, the owner's revert wins.
- **The 30-day edge**: the restore and the revert are refused once `now ≥ purge_after`, checked under the row lock,
  whether or not the purge has run. The purge locks the row `FOR UPDATE SKIP LOCKED` and checks again, so the two
  never both apply.
- **A deactivated account elsewhere**:
  - Register and forgot send a fresh `account_deletion_scheduled` (a new "Keep my account" link, no device line)
    to its address (owner, 2B2 item 7): someone who registered the address without the inbox and deleted the account
    at once must not leave the owner one email, perhaps in spam, as the only way back. Always 202. Register and
    forgot keep the shared per-address limit (3 an hour), taken for every address before the lookup, as since 2A.
    `/email/resend` stays silent, and an address reserved by another account's change record stays silent.
  - Login with the right password and Google: `401 auth_account_deactivated`.
  - Every email link is `token_invalid`, except the restore and the revert.
  - The dispatcher sends `email_changed` whatever the account's state (a deletion right after a confirm can't
    stop the revert link), `account_deletion_scheduled` only while the account can still be brought back, and
    everything else only to active accounts. An email-change request to an address a deactivated account holds
    doesn't tell that account's owner; the caller's side is unchanged (the same 202, their own
    `email_change_requested` notice naming the typed address, the request row, the audit event).
- **The late-write guard** (owner's review of 2B2 push 3, ADR-0020): register, forgot and a failed login read the
  account without a lock, so before adding an audit or outbox row about it they lock its row `FOR KEY SHARE` in the
  same transaction and write nothing if it's gone. A purge committing between the read and the write can't leave
  a row naming the real ID behind. Register takes it after its address lock (`IAddressLocks`' order).
- **The purge** (§7's retention table; daily at 03:30 UTC) and **retention** (04:00 UTC) run as Hangfire jobs with no
  arguments, so no user ID is stored with a job.

**Sessions.**
- One active session per (user, device); one signed-in account per device.
- Signing in on a new device sends a "new sign-in" email (device name, platform, time) through the outbox,
  except for the account's first session ever, on any device: the app's automatic sign-in after Create account, a
  Google sign-up, or whichever sign-in comes first. There's no earlier device to warn (owner, 2026-12-15, 2C stop
  C, Q1). The rule reads the account's sessions, ended ones too: they're deleted only with the account.
- Changing or resetting the password revokes the other sessions and sends a security email.

**Unverified email.** The user can use the app and sync. A verified email is required for changing
email, adding a password, exporting data and linking Google (§2.4).

### 10.3 Endpoints (v1)

| Method and path | Who | Body → response |
|---|---|---|
| `POST /v1/auth/register` | anonymous | `{email, password, locale}` → 202 |
| `POST /v1/auth/email/verify` | anonymous | `{userId, token}` → 204 |
| `POST /v1/auth/email/resend` | anonymous | `{email}` → 202 |
| `POST /v1/auth/login` | anonymous | `{email, password, device}` → 200 `TokenPair` |
| `POST /v1/auth/google` | anonymous | `{idToken, device, locale?}` → 200 `TokenPair` (`isNewAccount`) / 409 `auth_link_requires_verification`, `auth_link_requires_sign_in`, `auth_provider_conflict` / 503 `auth_provider_unavailable` |
| `POST /v1/auth/refresh` | refresh token | `{refreshToken, deviceId}` → 200 `TokenPair` |
| `POST /v1/auth/logout` | user | → 204 (revokes the current session) |
| `POST /v1/auth/password/forgot` | anonymous | `{email}` → 202 |
| `POST /v1/auth/password/reset` | anonymous | `{userId, token, newPassword}` → 204 (revokes all sessions) |
| `POST /v1/auth/account/restore` | anonymous (token) | `{userId, token, newPassword}` → 204 ("Keep my account", ADR-0029: brings a deleted account back before `purge_after` with a new password; the token is checked first, every refusal is `token: ["token_invalid"]`). 2B2 |
| `POST /v1/auth/reauth` | user | `{purpose, password}` or `{purpose, googleIdToken}` → 200 `{reauthToken, expiresAt}`; the token goes in `X-Reauth-Token` (§10.2) |
| `GET /v1/me` | user | → `{id, email, emailVerified, hasPassword, providers: [{provider, displayName, inboxProven}], locale, createdAt}`. `inboxProven` (2C B1) is the link's flag: a Google link that isn't inbox-proven goes at the next password change, so the app warns first; always false for `password` |
| `PATCH /v1/me` | user | `{locale}` → 200 |
| `POST /v1/me/google` | user + verified + re-auth `link_google` (password only) | `{idToken}` → 204 (link while signed in, §10.2). 2B1 push 3 |
| `DELETE /v1/me/google` | user + re-auth `unlink_google` (password or Google) | → 204, a security email and an audit event; 409 when no other sign-in method (a password) would remain. 2B1 push 3 |
| `POST /v1/me/password` | user + re-auth + verified | `{newPassword}` → 200 `{removedSignInMethods}` (adds or changes the password; §10.2) |
| `POST /v1/me/email` | user + re-auth + verified | `{newEmail}` → 202 (verification to the new address, notice to the old one) |
| `POST /v1/me/email/confirm` | anonymous (token) | `{userId, token}` → 204 |
| `POST /v1/me/email/revert` | anonymous (token) | `{userId, token}` → 204 (ADR-0029; the 7-day "this wasn't me" link; it also works on a deleted account until `purge_after` and cancels the pending deletion, 2B2) |
| `GET /v1/sessions` | user | → `[{id, deviceName, platform, appVersion, createdAt, lastSeenAt, current}]` |
| `DELETE /v1/sessions/{id}` · `DELETE /v1/sessions` | user | → 204 (one session, or all except the current one) |
| `DELETE /v1/me` | user + re-auth `delete_account` | → 202 (deactivated now, purged after 30 days; every session ended; the deletion email with the "Keep my account" link, §10.2). Verification not required. 2B2 |
| `POST /v1/me/exports` · `GET /v1/me/exports/{id}` | user + verified | → 202 `{exportId}` · `{status, downloadUrl?, expiresAt?}` |
| `GET /v1/books` | user | → `[{id, type, name, currencyCode, monthStartDay, weekStartDay, role, status, deletionRequestedAt}]` |
| `PUT /v1/books/{bookId}` | user | `{type, name, currencyCode, monthStartDay, weekStartDay, createdAt}` → 201/200 (idempotent create) |
| `DELETE /v1/books/{bookId}` · `POST /v1/books/{bookId}/restore` | owner (+ re-auth for delete) | → 202 (30-day grace) · 204 |
| `GET /v1/books/{bookId}/changes?after=&limit=` | member | → change page / 410 / 403 |
| `POST /v1/books/{bookId}/changes` | owner, editor | change batch → per-change results |
| `GET /v1/me/changes` · `POST /v1/me/changes` | user | user-scope pull and push |
| `POST /v1/books/{bookId}/attachments/{id}/upload-url` | owner, editor | → `{url, method: "PUT", headers, expiresAt}` (10 min) |
| `POST /v1/books/{bookId}/attachments/{id}/complete` | owner, editor | → 204 / 422 `attachment_*` |
| `GET /v1/books/{bookId}/attachments/{id}/download-url` | member | → `{url, expiresAt}` (5 min, `Content-Disposition: attachment`) |
| `GET /v1/config?platform=android&appVersion=` | anonymous | → `{minSupportedVersion, latestVersion, flags, killSwitches, notices, maintenance}` (ETag, `Cache-Control: private, max-age=3600`, so no shared cache holds a forced update; owner, Phase 1 review). Served from a 30 s server cache; a bad row serves the last good config, and with none since start → 503 `config_unavailable` (`no-store`, `Retry-After: 30`); the app keeps its cached config |
| `GET /v1/entitlements` | user | → `{plan, features, quotas}` (cached on the device) |
| `POST /v1/feedback` | anonymous or user | `{message, diagnostics?, appVersion, locale}` → 202 |
| `GET /health/live` · `GET /health/ready` | platform | → 200 / 503 (no details) |

- `device` is `{deviceId, deviceName, platform, appVersion}`.
- `TokenPair` is `{accessToken, accessTokenExpiresAt, refreshToken, refreshTokenExpiresAt, user, isNewAccount}`;
  `isNewAccount` is true only when a Google sign-in created the account (2B).
- **v1.1 adds:** invites and members, exchange rates (anonymous), push tokens, parser definitions
  (anonymous), the AI gateway, imports, subscription webhooks and Apple sign-in.
- **Admin** is a CLI, not HTTP (§16.4).

### 10.4 Rate limits

All limits use ASP.NET Core's built-in limiter and return `429 rate_limited` with `Retry-After`. A metric
counts 429 responses per class (its only label is the class: never an IP address or email). Pakistani
mobile networks often put many users behind one IP (carrier-grade NAT), so the per-IP limits are reviewed
against real staging traffic in Phase 4. The limits are kept in memory, per API instance (one instance in
v1).

**Device headers** (owner, 2A design review): `X-Device-Id` and `X-App-Version` are required on app
calls. `GET /v1/config` and the health endpoints accept them but never require them (old apps learn they
must update from `/v1/config`), and neither do `email/verify`, `password/reset`, `me/email/confirm`,
`me/email/revert` and `auth/account/restore` (2B2), which the website's pages call from a browser. The 426 rule applies wherever `X-App-Version` is sent.

**The client address** (owner, 2A review item 9): every per-IP limit keys IPv4 by the full address (an
IPv4-mapped IPv6 address counts as IPv4) and IPv6 by its /64 prefix, because an IPv6 client usually
controls a whole /64 and could use a new address for every request.

| Class | Endpoints | Limit |
|---|---|---|
| Sign-in | `login`, `google`, `reauth`, `me/google` (POST) | 10/min per IP, plus the per-email progressive delay (§10.2) |
| Account emails | `register`, `email/resend`, `password/forgot`, `me/email` | 5/h per IP and 3/h per normalized-email hash |
| Email-link tokens | `email/verify`, `password/reset`, `me/email/confirm`, `me/email/revert`, `auth/account/restore` | 10/min per IP (owner, 2A design review) |
| Refresh | `auth/refresh` | 30/min per device, and a ceiling of 120/min per client address over it (owner, 2A review item 4: a new `X-Device-Id` each time can't get round it) |
| Sync | pull · push | 120/min · 30/min per user |
| Attachments | presign, complete | 120/min per user |
| Export | `POST /v1/me/exports` | 1/day per user |
| Anonymous | `config` · `feedback` | 60/min · 5/h per IP |
| Default (signed in) | everything else | 300/min per user |

### 10.5 Error codes

The app maps each `code` to a localized message key `error.<code>`. An unknown code shows a generic
message along with the correlation ID.

| HTTP | Codes |
|---|---|
| 400 | `validation_failed` (field codes from §6.11, including the `password_*` codes, and `token: ["verify_requires_sign_in"]`, §10.2; re-auth field codes `purpose_invalid`, `reauth_one_credential`, `reauth_password_required`) |
| 401 | `auth_token_missing`, `auth_token_invalid`, `auth_token_expired`, `auth_invalid_credentials`, `auth_social_token_invalid`, `auth_refresh_invalid`, `auth_refresh_reuse_detected`, `auth_session_revoked`, `auth_account_deactivated` (the device removes that account's data) |
| 403 | `auth_reauth_required`, `auth_email_not_verified`, `book_access_revoked` (ADR-0011), `book_read_only`, `forbidden` |
| 404 | `book_not_found` (also returned to non-members, so books can't be discovered), `attachment_not_found`, `export_not_found`, `not_found` |
| 405 / 415 | `method_not_allowed`, `unsupported_media_type` (generic HTTP errors, added in Phase 1) |
| 409 | `auth_link_requires_verification`, `auth_link_requires_sign_in` (an account has the address, and Google isn't authoritative for it; 2B), `auth_provider_conflict` (the address's account is linked to a different Google account; 2B), `auth_last_sign_in_method` (removing Google would leave no way to sign in; 2B), `auth_sign_in_conflict` (two sign-ins on one device at once, and the retry lost too), `book_id_conflict`, `attachment_not_uploaded`, `export_not_ready`, `account_owns_shared_books` [v1.1] |
| 410 | `sync_cursor_expired` |
| 413 | `payload_too_large`, `sync_batch_too_large` |
| 422 | `idempotency_key_reused`, `attachment_too_large`, `attachment_type_not_allowed`, `attachment_has_metadata` |
| 426 | `app_version_unsupported`, `sync_protocol_unsupported` |
| 429 | `rate_limited`, `export_rate_limited` |
| 500 / 503 | `internal_error`, `service_maintenance`, `config_unavailable` (`/v1/config` has no good config since the server started), `auth_provider_unavailable` (Google's keys can't be had and none were since start, or Google sign-in isn't configured; `Retry-After: 30`; 2B) |

Per-change results inside a `200` push response use the validation codes plus `dependency_rejected`,
`entity_unknown`, `field_not_writable` and `change_id_reused` (see the sync protocol).

## 11. Screens and key flows (SPEC §6)

### 11.1 Screen map

```
App shell
├─ Header (every main screen): Book switcher · Search · Sync status · Privacy toggle
├─ Bottom navigation
│  ├─ Home: net worth (assets / liabilities) · this period's income and expense · budget progress ·
│  │        bills due in the next 7 days · recent transactions · one insight · quick add
│  ├─ Transactions: list ⇄ calendar · filters · bulk select · day detail
│  ├─ + Add (modal): entry screen with keypad and quick text · templates · repeat last
│  ├─ Reports: categories (donut) · income vs expense trend · monthly report · net worth ·
│  │           by account / tag / payee · compare periods · drill-down · table view on every chart
│  └─ More
│     ├─ Accounts → account detail (balance, history, reconcile, credit-card panel, debt panel)
│     ├─ Budgets → budget detail (progress, pace, per-day allowance, history)
│     ├─ Bills & recurring → bill sheet (mark paid / skip) · rule editor
│     ├─ Debts · Categories (reorder, hide, merge) · Tags (rename, merge) · Templates
│     ├─ Books & members (v1: books only) · Import / Export / Backup (CSV, backup, restore, full export)
│     ├─ Settings (F33) · Sync issues inbox · Help & feedback · Legal · About
├─ Overlays: onboarding · sign-in / sign-up · app lock · forced update · maintenance notice
└─ Dev flavor only: component gallery (light/dark × LTR/RTL × text scale 1.0/2.0)
```

Every list screen has the three standard states: a skeleton while loading; an empty state with one
clear action; an error state with retry. Offline and sync status are always visible in the header.

### 11.2 Text wireframes for the key flows

**1. Onboarding (F1, under 60 s; every step after currency can be skipped; no permission prompts)**
```
[1 Language]            [2 Currency]               [3 Number format]
 ● English               Rs  PKR  ✓ (preselected)    ○ 12,34,567  (lakh / crore)
 ○ اردو                  Change currency…            ● 1,234,567  (international)
 [Continue]              [Continue]                  [Continue]        Skip
[4 Account]                           [5 Starting accounts]
 Your data stays on this phone         ☑ Cash        Rs [   5,000 ]
 until you choose to back it up.       ☑ JazzCash    Rs [       0 ]
 [Start without an account]            ☐ Easypaisa  ☐ Bank  ☐ Credit card
 [Sign in / Sign up] → auth screens    [Continue]                   Skip
[6 Monthly budget]                    [7 Help improve the app]
 Rs [ 50,000 ]  (optional)             Share anonymous usage statistics?
 [Continue]               Skip         Never amounts, notes, names or messages.
                                       [Yes, share]   [No, thanks]   → Home
                                       Crash reports are on to help fix bugs;
                                       you can turn them off in Settings.
```
Signing in to an account that already has books skips steps 5–6 and goes straight to the initial sync
(with a progress bar).

**2. Add or edit a transaction (F10, F11; three taps: +, category, Save)**
```
┌ Expense │ Income │ Transfer ─────────────────────── ✕ ┐
│                                      ↓ Rs 1,250      │  amount: tabular figures, sign and icon
│                                        1000 + 250    │  calculator line
│ [☕ Chai & snacks ▾]   [💵 Cash ▾]   [Today ▾]          │  last-used account preselected
│ Note…              #tags    📎 Receipt                  │
│ ┌ Recent ───────────────────────────────────────────┐ │
│ │ ☕ Chai   🥛 Doodh   ⛽ Petrol   🛒 Kiryana        │ │  category grid, recent first
│ │ 📱 Load  ⚡ Bijli    🏠 Rent     … All            │ │
│ └───────────────────────────────────────────────────┘ │
│   7    8    9    ÷                                     │
│   4    5    6    ×                                     │
│   1    2    3    −                                     │
│   .    0    ⌫    +                                     │  "." hidden when decimals are off
│ [Save & add another]                 [   Save ✓   ]   │  haptic on save
└────────────────────────────────────────────────────────┘
 Quick text: [ petrol 3000 jazzcash ]  →  Rs 3,000 · Petrol · JazzCash · Today   [Use] [Edit]
```
Editing opens the same screen pre-filled, plus Delete (with undo) and Duplicate. A refund is "Income"
with the "This is a refund" switch, which narrows the category picker to expense categories.

**3. Transfer (F10)**
```
 From [📱 JazzCash ▾]   →   To [🏦 HBL ▾]
 Amount  Rs [ 20,000 ]
 Fee     Rs [     20 ]   ⓘ Counted as an expense in "Fees & charges"
 [Today ▾]   Note…
 [Save]
```
Debts use the same screen. "Lend to Ali" opens a transfer from Cash to the "Ali (lent)" account.

**4. Reconcile (F9)**
```
 HBL Current · Reconcile
 Balance in the app        Rs 12,340
 Actual balance            Rs [ 12,000 ]
 Difference                −Rs 340
 Recorded as a balance adjustment today. It isn't counted as spending.
 [Reconcile]
```

**5. Create a budget (F16)**
```
 Name       [ Monthly spending ]
 Period     ( Weekly ) (● Monthly ) ( Yearly )
            This period: December 2026 · 25 Nov – 24 Dec       (book's month starts on the 25th)
                         (start day 1–15 → named after the start month; 16–31 → the next month)
 Amount     Rs [ 50,000 ]
 Covers     (● Everything ) ( Chosen categories → tree with checkboxes )
 Rollover   (● None ) ( Unspent ) ( Unspent and overspent )
 Alerts     ☑ 80%   ☑ 100%   + Add
 [Create budget]
```

**6. Mark a bill paid (F18)**
```
 Bills · Upcoming and overdue
  ⚡ K-Electric       due 5 Dec    OVERDUE · 2 days   variable   ›
  📶 PTCL             due 10 Dec   in 8 days          Rs 3,499   ›
 ─ sheet ───────────────────────────────────────────
  K-Electric · due 5 Dec
  Amount  Rs [ ______ ]   Last time: Rs 7,800
  From    [ 🏦 HBL ▾ ]     Date [ Today ▾ ]
  [Mark paid]        [Skip this bill]
```

**7. Invite and join a book [v1.1] (sketch only; designed when v1.1 team books start)**
```
 Owner: Books & members › "Ghar" › Invite → link or code (expires in 7 days) → share sheet
 Joiner: opens the link → app → "Join 'Ghar'?" → request sent → owner approves → book appears
```

**8. Guest → account (F3)**
```
 Banner: ⚠ Not backed up. [Back up]  → Sign up / Sign in
 New account:      "Your 1 book will be uploaded and kept exactly as it is."  → progress → Done
 Existing account: This phone has data that isn't in your account.
                   (● Merge into "Personal" ) ( Keep as a separate book ) ( Discard this phone's data )
   Merge → match accounts:  Cash (phone)     → [ Cash ▾ ]          (or "Add as new")
                            JazzCash (phone) → [ Add as new ▾ ]
           Categories and tags are matched automatically.  [Review summary] → [Merge]
   Discard → "Save a backup file first?" [Save backup] [Discard without backup]
```

**9. Resolve a sync conflict**
```
 Sync issues (2)
  ⚠ Note changed on two devices · Rs 1,250 · 2 Dec          ›
  🗑 Deleted on another device · Rs 400 · 1 Dec              ›
 ─ detail ─────────────────────────────────────────────
  Note
  This phone:          "chai with Ali"
  Other device (kept): "chai"
  [Keep mine]   [Keep theirs]
 ─ deleted ────────────────────────────────────────────
  This transaction was deleted on another device, so your edit wasn't applied.
  [Restore with my edit]   [Discard my edit]
```

**10. Delete account (F37)**
```
 Settings › Account › Delete account
  What happens: you're signed out everywhere · data is removed from our servers within 30 days
               · this phone's data for this account is removed
  [Download my data first]   (full export, F30)
  Confirm with your password or Google → [Delete my account]
  → signed out → "Start without an account" or close
```

## 12. Visual direction (SPEC §2.7; no brand inputs, so three options)

Shared by all three: calm and uncluttered, one job per screen, amounts as the most prominent text,
tabular figures, never color alone (signs and icons too), a designed dark theme, subtle motion, and a
single icon set (Lucide, 24 px grid, 2 px stroke).

**Decided: A, Sukoon** (ADR-0025, owner, 2026-12-02). Phase 1 builds the design system from **A's
tokens only**: the "A light" and "A dark" columns below, Inter, radius 12 / 16, and soft shadows in
light mode with tonal steps in dark mode. B and C stay here as a record of the comparison, which is in
`docs/design/visual-directions.html`, and aren't built.

### 12.1 The three directions

| | **A. Sukoon** (سکون, "calm") | **B. Siyahi** (سیاہی, "ink") | **C. Bahaar** (بہار, "spring") |
|---|---|---|---|
| Mood | Calm teal on warm paper; quiet and trustworthy | Ink and saffron; editorial and high-contrast | Indigo and coral; friendly and fresh |
| Latin font | Inter | IBM Plex Sans | Source Sans 3 |
| Urdu font | Noto Nastaliq Urdu (all three) | ← | ← |
| Shape | Radius 12 (cards) / 16 (sheets) | Radius 4 / 8, hairline dividers, flat | Radius 16 / 24, soft tonal cards |
| Elevation | Light shadows (light), tonal steps (dark) | None; borders only | Tonal surfaces only |
| Amounts | Semibold 600 | Bold 700, larger display size | Semibold 600 |

**Color tokens with measured contrast** (WCAG 2.x, computed in Phase 0; text needs 4.5:1, outlines 3:1):

| Token | A light | A dark | B light | B dark | C light | C dark |
|---|---|---|---|---|---|---|
| background | `#FAFAF7` | `#0F1413` | `#FBF8F2` | `#101217` | `#F7F7FB` | `#111218` |
| surface | `#FFFFFF` | `#151B1A` | `#FFFFFF` | `#171A21` | `#FFFFFF` | `#181A22` |
| surfaceContainer | `#F1F3EF` | `#1C2321` | `#F3EEE4` | `#1F232B` | `#EEEEF6` | `#20222C` |
| onSurface | `#1B1F1E` (16.7) | `#E1E6E3` (13.8) | `#161A22` (17.4) | `#ECEDEF` (14.9) | `#1A1B23` (17.1) | `#E4E4EE` (13.8) |
| onSurfaceVariant (muted) | `#4F5A57` (7.2) | `#A9B4B0` (8.2) | `#555B66` (6.8) | `#A6ABB5` (7.6) | `#545766` (7.2) | `#A9ABBC` (7.6) |
| outline | `#6F7A77` (4.4) | `#8A9591` (5.6) | `#757B86` (4.3) | `#868B95` (5.1) | `#747789` (4.4) | `#8A8DA0` (5.3) |
| primary | `#0B6B5E` (6.4) | `#6FD3C1` (9.8) | `#1F2430` (15.5) | `#F2C14E` (10.4) | `#4148C8` (7.0) | `#BFC2FF` (10.2) |
| onPrimary | `#FFFFFF` (6.4) | `#00382F` (7.3) | `#FFFFFF` (15.5) | `#2A1F00` (9.7) | `#FFFFFF` (7.0) | `#1B1F7A` (8.1) |
| primaryContainer / on | `#CDEBE4` / `#00201B` (13.6) | `#0F4F45` / `#CDEBE4` (7.5) | `#F6DFAE` / `#2A1F00` (12.4) | `#4A3A10` / `#F6DFAE` (8.5) | `#E0E0FF` / `#0B0F5E` (13.1) | `#2E3399` / `#E0E0FF` (7.9) |
| income (+, ↓ icon) | `#1E7A3C` (5.4) | `#7BD68E` (9.9) | `#276F47` (6.1) | `#7FD69C` (10.0) | `#1F7A5C` (5.3) | `#6FD9B4` (10.1) |
| expense (−, ↑ icon) | `#A8322D` (6.7) | `#F2A7A0` (9.0) | `#B4342C` (6.1) | `#FF8F86` (7.9) | `#B83A0B` (5.8) | `#FFB089` (9.8) |
| warning | `#8A5A00` (5.9) | `#F0C06A` (10.4) | `#8C5A00` (5.9) | `#F2C14E` (10.4) | `#8A5A00` (5.9) | `#F0C06A` (10.3) |
| error | `#B3261E` (6.5) | `#F2B8B5` (10.2) | `#B3261E` (6.5) | `#F2B8B5` (10.2) | `#B3261E` (6.5) | `#F2B8B5` (10.2) |

Ratios are against `surface`. Income and expense also pass on `surfaceContainer` (all ≥ 4.5). Transfers
use `onSurfaceVariant` with a ⇄ icon.

### 12.2 Type scale

Sizes and line heights in logical pixels. Amounts always use the Latin font with tabular figures
(`FontFeature.tabularFigures()`), including in Urdu (Western digits).

| Token | Latin | Urdu (Nastaliq) | Use |
|---|---|---|---|
| amountDisplay | 36/44 (B: 40/48) | — | Home total |
| amountLarge | 28/36 | — | Entry screen |
| headline | 24/32 | 24/44 | Screen titles |
| title | 20/28 | 20/38 | Section titles, sheet titles |
| titleSmall | 16/24, 600 | 17/32 | List headers |
| body | 16/24 | 17/32 | Default text |
| bodySmall | 14/20 | 15/28 | Secondary text |
| label | 14/20, 500 | 15/28 | Buttons, chips |
| caption | 12/16 | 13/24 | Metadata |

Nastaliq gets about 1.9× line height and +1 px size. Text must reflow up to 200% scale; no text is
clipped to one line except amounts, which shrink to fit.

### 12.3 Spacing, radius, elevation, motion

- **Spacing** (4-pt grid): `0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 64`. Screen gutter 16. List row
  height ≥ 56. Touch targets ≥ 48 × 48.
- **Radius**: `xs 4 · sm 8 · md 12 · lg 16 · xl 24 · full`. Each direction maps cards and sheets onto
  this scale (§12.1).
- **Elevation**:
  - `level0` flat; `level1` cards; `level2` sheets and the add button; `level3` dialogs.
  - Dark themes use tonal surface steps (+4%, +8%, +11% lightness), never just inverted shadows.
- **Motion**:
  - Durations 120 / 220 / 320 ms, standard easing `cubic(0.2, 0, 0, 1)`.
  - With the system's reduce-motion setting on, transitions become instant cross-fades.
  - A light haptic tap on save.

### 12.4 Components (built in Phase 1 into the gallery; more added in later phases)

| Component | Notes |
|---|---|
| AmountText | Sign, currency display, tabular figures, size variants, kind color *and* icon, privacy mask (`Rs ••••`), shrink-to-fit, LTR isolation inside RTL text |
| AmountKeypad | Digits and operators, backspace, optional decimal key, haptics, 48 dp keys |
| CategoryGrid / CategoryTile | Icon plus a name of up to 2 lines; tested with the longest Urdu names |
| AccountChip / AccountPicker | Icon, name, balance; archived accounts hidden |
| TransactionRow | Icon, title (payee or category), subtitle (account · note), amount, pending and attachment badges |
| DateChip / DateSheet | Today / Yesterday / pick a date; optional time |
| BudgetBar | Progress with a pace marker. Over budget uses a striped fill *and* a text label, not color alone |
| StatTile | Label plus AmountText (home and report summaries) |
| ChartCard | Donut (top 6 + Other, direct labels), trend (income solid, expense dashed, with markers), bars; a table-view toggle on every chart |
| CalendarDayCell | Day number plus tiny income and expense totals; selected and today states |
| BillRow | Due / overdue / paid badges with text |
| InsightCard | Dismissible, one action |
| SyncStatusIndicator · OfflineBanner · NotBackedUpBanner | Always visible in the header or body |
| BookSwitcher · PrivacyToggle · SearchField · FilterChips | Header and lists |
| EmptyState · ErrorState · Skeleton | Standard states |
| PinPad · BiometricButton | App lock |
| ConflictCard | "This phone" vs "Other device", with actions |
| SettingsTile · SectionHeader · BottomNav (center Add) · Sheet · Dialog · SnackBar with Undo · form fields (text, money, select) | Building blocks |

The app icon, store screenshots and feature graphic follow the chosen direction (Phase 7).

## 13. Localization and RTL (F34)

- **Strings.**
  - gen-l10n with `app_en.arb` and `app_ur.arb`. Keys are namespaced with a camelCase prefix
    (`entrySave`, `errorBookAccessRevoked`, `navHome`), because gen-l10n accepts only Dart identifiers
    as keys (Phase 1). Every key has a description (`required-resource-attributes`).
  - ICU plurals and selects; strings are never concatenated.
  - Machine-drafted Urdu is listed in PROGRESS.md per phase for review by a native speaker.
- **Numbers and money** go through our own formatter (§6.2), not `intl`'s currency format, so lakh
  grouping, Western digits and the symbol choice behave the same in both locales.
- **RTL.**
  - Layouts use `EdgeInsetsDirectional`, `AlignmentDirectional` and start/end only.
  - Direction-carrying icons (arrows, chevrons) mirror; icons that represent objects don't.
  - Amounts, dates and Latin names are wrapped in an LTR isolate inside Urdu text, so `−Rs 1,250` never
    reorders.
- **Typeface (ADR-0015).** Phase 1 benchmark on the reference phone: a 200-row list with the longest
  Urdu category names and notes, profiled in profile mode. If the 90th-percentile frame time is over
  16 ms, lists, tables and the category grid use Noto Naskh Arabic, and headings stay Nastaliq.
- **Runtime switch.** Changing the language applies immediately and is saved in UserSettings.
- **Other text.** Email templates (Phase 2), the store listing (Phase 7), seeded category names and
  quick-text keywords (§6.9, §6.10) all exist in English and Urdu.

## 14. Analytics and success metrics (SPEC §2.6, D8)

### 14.1 Rules

- **Consent.**
  - Asked as the last onboarding step, and changeable in Settings.
  - **Nothing is sent, or created in the SDK, before consent.** The SDK is initialized only after "Yes".
- **Identity.**
  - A random install ID (UUIDv4) is the only identity. It's separate from the sync `deviceId` and is
    never linked to the account or its email.
  - Turning analytics off deletes the ID and stops the SDK. Turning it back on creates a new ID.
- **PostHog configuration.**
  - EU host.
  - Off: autocapture, session replay, surveys, feature flags (remote config covers flags), and person
    profiles (`identify` and `alias` are never called).
  - IP capture is disabled in the project settings. Default device properties are stripped where the
    SDK allows (verify in Phase 2). **Settled in 2D** (owner, 2026-12-18): there's no SDK, so no default
    device properties are added (Transport, below).
  - Data retention is 12 months at most. **Verified in 2D**: the Free plan keeps 1 year.
  - Dev and staging use a separate project. **Changed** (owner, 2026-12-18): PostHog's Free plan allows one
    project, "Kitaab dev" (eu.posthog.com; "Discard client IP data" on; web autocapture, heatmaps, web
    vitals and session replay off; nothing connected). Projects for staging and production are a
    **Phase 4 decision**.
- **Transport** (owner, 2026-12-18, ADR-0004 amendment). Our own client in `lib/core/analytics`, not the
  SDK, sends to PostHog's capture v1 API: `POST https://eu.i.posthog.com/i/v1/analytics/events`, with the
  public project key as a Bearer token, `options.process_person_profile: false` and `$geoip_disable: true`.
  - Before consent the client isn't built, so "nothing is created before consent" holds for it as for the SDK.
  - **Fallback**: if capture v1 changes, the legacy `POST https://eu.i.posthog.com/batch/` (`api_key` in the
    body, `$process_person_profile: false` as a property).
  - **The key** (`phc_…`, public; it ships in the app) is `POSTHOG_PROJECT_KEY` in
    `mobile/config/<flavor>.json`. Empty turns analytics off; staging and prod stay empty until Phase 4.
  - Tests and CI never send a real event.
- **Allowed properties only.** Each event is a Dart class in a sealed `AnalyticsEvent` hierarchy, with
  enum or bucketed properties. A unit test checks every event against this table. A lint/grep rule in
  CI fails on any `capture(` call outside `core/analytics`. **That rule is a test** (2D): it scans `lib/`
  and fails on `capture(`, the transport or the PostHog host outside `lib/core/analytics`, and CI runs it
  with `flutter test`.
  - **How it holds** (2D push 4): features report through named methods on `Analytics`
    (`signedIn`, `languageChanged`, …), so `capture(` appears only in the module. The crash backend's own
    `capture` was renamed `report`, so the rule needs no exception. The test also fails if one of its patterns
    stops matching inside the module (it can't pass by matching nothing).
  - **Only the events a phase wires exist.** 2D has the six it sends (`onboarding_completed`, `app_opened`,
    `sign_up_completed`, `sign_in_completed`, `settings_changed` for language, number grouping and crash
    reporting, `forced_update_shown`); each later event arrives with its feature, and its row in the table test.
  - **The key in the secret scan**: gitleaks' `generic-api-key` reports the dev key by its entropy.
    `.gitleaks.toml` keeps every default rule and allows only that rule, in `mobile/config/*.json`, for a
    `phc_…` value; `phx_`, `phs_` and anything else there are still reported.
- **Never sent**: amounts, balances, notes, payees, custom names (accounts, categories, tags, books),
  notification or SMS text, emails, IDs of rows.

### 14.2 Properties sent with every event

`app_version` (semver) · `os_major` (int) · `lang` (`en` / `ur`) · `is_guest` (bool) ·
`days_since_install` (int, capped at 365; the install date is stored locally at first launch).

### 14.3 Events (v1)

| Event | When | Allowed properties |
|---|---|---|
| `onboarding_completed` | After consenting during onboarding | `mode` (guest / account), `auth_method` (none / email / google), `starting_accounts` (0–10), `budget_set` (bool), `skipped_steps` (list of step enums), `duration_s` (int, capped at 600) |
| `app_opened` | Cold start or return to the foreground | `cold_start` (bool) |
| `entry_saved` | Any transaction saved by the user | `method` (keypad / quick_text / template / repeat_last / bill_paid), `kind`, `duration_ms` (+ tap to save, capped at 120,000; null otherwise), `quick_text_edited` (bool / null), `has_note`, `has_attachment` (bool), `tag_count` (0–10), `first_entry` (bool), `hours_since_install` (0–48; only when `first_entry`) |
| `quick_text_parsed` | Parser preview shown | `outcome` (full / partial / none), `detected` (list of amount / category / account / date / kind) |
| `sign_up_completed` · `sign_in_completed` | Auth success | `method` (email / google), `from_guest` (bool; sign-up only) |
| `guest_upgrade_completed` | Guest data uploaded, merged or discarded | `choice` (new_account / merge / separate_book / discard) |
| `backup_created` · `backup_restored` | Local backup | `includes_receipts` (bool), `trigger` (manual / reminder) |
| `csv_exported` | CSV shared | `range` (month / year / custom / all), `filtered` (bool) |
| `budget_created` | Budget saved | `period`, `scope` (overall / categories), `rollover` |
| `recurring_rule_created` | Rule saved | `freq`, `posting_mode`, `variable_amount` (bool) |
| `bill_marked_paid` | Bill posted | `variable_amount`, `overdue` (bool) |
| `report_viewed` | Report opened | `report` (categories / trend / monthly / net_worth / by_account / by_tag / by_payee), `view` (chart / table) |
| `search_performed` | Search run | `has_filters` (bool), `results` (0 / 1–10 / 11–100 / 100+) |
| `sync_issue_resolved` | Inbox action | `kind` (field_conflict / deleted / rejected / purged), `resolution` (keep_mine / keep_theirs / restore / discard) |
| `app_lock_enabled` | App lock turned on | `method` (pin / biometric / pin_and_biometric) |
| `notification_permission_result` | After the in-context request | `granted` (bool), `context` (bill / budget / debt / card) |
| `settings_changed` | Enum settings only | `setting` (theme / language / number_grouping / currency_display / decimals / date_format / crash_reporting), `value` (the enum value; never free text) |
| `forced_update_shown` · `rate_prompt_result` | — | `result` (shown / accepted / dismissed; rate prompt only) |

### 14.4 How each metric is calculated (SPEC §2.6)

All metrics cover consenting installs only.

| Metric | Formula |
|---|---|
| Activation | Of the installs with `onboarding_completed` in cohort week W: the share whose `entry_saved` with `first_entry = true` has `hours_since_install < 24` |
| Retention (week 2 / month 2) | Of installs first seen in week W (first event with `days_since_install` 0–1): the share with ≥ 1 `entry_saved` where `days_since_install` is in 7–13 / 30–59 |
| Habit | For each week, the median over weekly active installs (≥ 1 `app_opened`) of the number of distinct days with ≥ 1 `entry_saved` |
| Entry speed | Median `duration_ms` of `entry_saved` with `method` in {keypad, quick_text}. Goal ≤ 5,000 |
| Quick-entry quality | Share of `entry_saved` with `method = quick_text` and `quick_text_edited = false` |
| Backup adoption | Of the installs with `onboarding_completed.mode = guest`: the share with `backup_created`, `sign_up_completed.from_guest` or `guest_upgrade_completed` by `days_since_install ≤ 30` |
| Crash-free sessions | Sentry release health (target ≥ 99.5%) |
| Store rating | Google Play Console |
| Sync conflicts per 1,000 changes | Server: a daily job counts `conflict` results and applied changes in `sync.applied_changes` and sends one aggregate PostHog event `sync_daily_stats {changes, conflicts, rejections}` (no user, no install ID) |

Phase 7 builds a PostHog dashboard with these, plus the Sentry and Play Console figures.

## 15. Security and privacy

### 15.1 Baselines (SPEC §13)

| Area | Implementation | Verified |
|---|---|---|
| Authentication (ASVS V2/V3, MASVS-AUTH) | §10.2: ES256 JWT, rotating refresh with reuse detection, breached-password check, progressive delays, re-authentication for sensitive actions | Phase 2 tests, Phase 7 review |
| Access control (V4) | Membership query filters + role policies in one place; an authorization matrix test for every endpoint and synced entity | Phases 2–6, CI |
| Validation and injection (V5) | FluentValidation from the shared rules; EF Core parameterization only; CSV formula escaping; unknown JSON fields rejected | Every phase |
| Cryptography and storage (V6, MASVS-STORAGE) | Device: SQLite3MultipleCiphers with a Keystore key; tokens, PIN hash and keys in secure storage; DB excluded from cloud backup. Server: DO-managed encryption at rest (verify in Phase 4), Data Protection keys in the DB | Phases 1–2 |
| Errors and logging (V7) | ProblemDetails without stack traces; Serilog denylist; tests check logs and crash payloads for tokens, amounts and emails | Phase 1 onward |
| Data protection (V8, MASVS-PRIVACY) | §15.3 inventory; app lock, privacy mode, hiding content in the switcher; analytics allowlist | Phases 2–7 |
| Communications (V9, MASVS-NETWORK) | TLS 1.2+ (terminated by App Platform), HSTS, Android network security config with cleartext off (dev flavor allows `10.0.2.2`/`localhost` only); no certificate pinning in v1 (D14) | Phase 1 |
| Files (V12) | Presigned uploads to a private bucket; magic bytes, size, and a metadata-marker scan on `complete`; downloads use `Content-Disposition: attachment` | Phase 4 |
| Supply chain (V14) | Pins and lock files, Dependabot, vulnerability scans, license gate, gitleaks, Trivy, actions pinned by SHA | Phase 1 |
| Resilience (MASVS-RESILIENCE, L1 only) | Root heuristics (in our own Kotlin) show a warning only; R8 obfuscation with split debug info | Phases 2 and 7 |

### 15.2 Threats that shaped the design

| Threat | Response |
|---|---|
| Lost or stolen phone | App lock, encrypted database, Keystore keys, content hidden in the switcher, remote session revoke |
| Account takeover | Rate limits and delays, breached-password check, new-sign-in emails, refresh-reuse detection, re-auth for sensitive actions, no auto-linking to unverified accounts |
| Data seen by a non-member | Membership filter on every query plus explicit role checks in sync; matrix tests; `404` for non-members |
| Malicious upload | Type allowlist by magic bytes, size cap, private bucket, short-lived URLs, no inline rendering |
| PII leaking into telemetry | Allowlisted analytics, scrubbed crash reports, log denylist, tests |
| Wiping data through a bug | Local deletion only on a confirmed `book_access_revoked` (ADR-0011); unreadable databases are never deleted silently |

### 15.3 Data inventory (drives the privacy policy and Play's Data safety form)

| Data | Where | Purpose | Retention | Processors |
|---|---|---|---|---|
| Email, password hash, Google ID | Server (identity) | Account, sign-in | Until deletion + 30 days | DigitalOcean |
| Financial records (books, accounts, transactions, notes, payees, receipts) | Device; server for signed-in users | The service itself (sync, backup) | Until deleted (tombstones 180 days; account purge 30 days; backups up to 60 days after deletion, ADR-0013) | DigitalOcean |
| Device name, platform, app version | Server (sessions) | Session list, security alerts | Session lifetime + 30 days | DigitalOcean |
| Security audit events (no PII in `details`) | Server | Security investigations | 12 months; pseudonymized when the account is purged (ADR-0020) | DigitalOcean |
| Emails sent (address, template) | Postmark | Verification, reset, security alerts | 45 days of content and activity (Postmark's default; checked in Phase 2). A shorter period (7–365 days) is a paid add-on on Pro plans and above, starting at $5/month: not planned. Link and open tracking are off (`X-PM-TrackLinks: None`, no open tracking) | Postmark |
| Crash reports (stack traces, device model, OS, app version; scrubbed) | Sentry EU | Fixing crashes | Sentry plan retention (30–90 days) | Sentry |
| Analytics events (§14, anonymous) | PostHog EU | Product improvement | ≤ 12 months | PostHog |
| Feedback text and optional diagnostics | Server | Support | 12 months | DigitalOcean |

### 15.4 Device security details (F4)

- **PIN.** 4–6 digits. Stored as PBKDF2-HMAC-SHA256 with a per-install salt. The iteration count is
  tuned in Phase 2 to about 250 ms on the reference phone. The hash is kept in secure storage.
- **Wrong PINs.** 5 attempts are free. After that, waits of 30 s, 1 min, 5 min, 15 min and then 1 h
  each. Data is never wiped.
- **PIN reset with the phone's screen lock** (ADR-0024; no custom Kotlin).
  - When the user turns on app lock, and only if the phone has a screen lock (`isDeviceSupported()`),
    the app asks once: "If you forget your PIN, allow resetting it with this phone's screen lock,
    fingerprint or face?", with the note "Anyone who can unlock this phone could then reset your app
    PIN."
  - **Allow** is the highlighted default, but the user must tap Allow or Don't allow. Back and tapping
    outside don't answer the question.
  - It can be changed later in Settings > App lock. Without a screen lock, the question isn't asked
    and the switch is disabled.
- **"Forgot PIN"** offers, in this order:
  1. **Reset is on and the phone has a screen lock**: "Use your phone's screen lock".
     - local_auth `authenticate(biometricOnly: false)`; the system prompt also accepts enrolled
       fingerprints and faces (R18).
     - On success, the user sets a new PIN at once, the attempt counter and backoff reset, and the data
       stays as it is. Works offline.
  2. **Reset is off, or there's no screen lock:**
     - **Signed in**: sign in again (online).
       - Same account: a new PIN is set, and local data, including unsynced changes, is kept.
       - A different account is rejected before anything unlocks. Its new session is revoked, and it
         never sees the old data.
     - **Guest**: restore from a backup file (F31), then set a new PIN.
     - **Anyone**, as the last resort: "Erase this phone's data and start again", behind two
       confirmations.
       - Signed in: when online, the app first tries to sync the pending changes. If that fails, or the
         phone is offline, it says how many unsynced changes will be lost. Synced data stays in the
         account.
       - Guest: all of this phone's data is lost.
     - Or keep trying PINs with the waits above. Data is never wiped automatically.
- **Biometrics** through `local_auth`, with the PIN as fallback.
- **Auto-lock** timeout: immediately, 1, 5 or 15 min.
- **Content in the app switcher** is hidden on Android 13+. Screenshot blocking is optional and also
  hides switcher content on older Android versions.

## 16. Environments, operations and costs

### 16.1 Environments

| | Local | Staging | Production |
|---|---|---|---|
| When created | Phase 1 | Phase 4, **after you approve the cost** | Phase 7, **after you approve the cost** |
| API | `dotnet run` against docker compose | App Platform, fra1, 1 container | App Platform, fra1, 1 container (scale out when needed) |
| Database | `postgres:18.7` container | Managed PostgreSQL 18, single node (or the $7 dev database if it offers PostgreSQL 18) | Managed PostgreSQL 18, single node, point-in-time recovery for 7 days |
| Object storage | Local S3 store (SeaweedFS, proposed) | Spaces bucket `…-staging` (versioning on) | Spaces bucket `…-prod` (versioning on) |
| Email | Mailpit | Postmark (only once real email is needed) | Postmark |
| Hostnames | `localhost` | `api.staging.<domain>` | `api.<domain>`; website at `<domain>` |
| App flavor | dev (`.dev` suffix) | staging (`.staging`) | prod |

Each environment has its own keys, secrets, bucket and Sentry/PostHog project.

### 16.2 Deploy and release

- **Backend**:
  1. A merge to `main` (from Phase 4) builds the image.
  2. Trivy scans it, then it's pushed to DigitalOcean Container Registry.
  3. App Platform deploys it to staging, running the EF migration bundle as a pre-deploy job first.
  4. Smoke tests check `/health/ready` and `/v1/config`.
  5. Production deploys only through a **manual `workflow_dispatch`** run by you. GitHub's
     required-reviewer gate isn't available for private repos on the Free plan.
  - Migrations follow expand/contract: they stay compatible with the previous API and app version.
- **Android**:
  1. Pushing a `v*` tag builds a signed AAB with the upload key from GitHub secrets.
  2. Gradle Play Publisher uploads it to the internal testing track.
  3. You promote it to closed testing or production in Play Console, with a staged rollout.

### 16.3 Monitoring and alerts

| Source | Alerts on |
|---|---|
| App Platform | Failed deploys, restarts, CPU and memory |
| Managed DB | CPU, disk, connections |
| Uptime check | `/health/ready` (DigitalOcean uptime checks; verify the free allowance in Phase 7) |
| Sentry | New issues and spikes (failed Hangfire jobs report to Sentry) |
| DigitalOcean billing | Budget alert at 120% of the approved monthly cost |

All alerts go by email to you.

### 16.4 Admin CLI (SPEC §16)

Admin commands are verbs inside the API binary, run with
`doctl apps console <app> api -- dotnet Kitaab.Api.dll admin <verb>`.

| Verb | Does |
|---|---|
| `find-user --email` | Look up a user |
| `resend-verification --user` | Resend the verification email |
| `disable-account --user` · `enable-account --user` | Block or unblock an account |
| `sync-state --book` | Show a book's sync state |
| `trigger-export --user` | Start a full data export |
| `trigger-deletion --user` | Start account deletion |
| `config get` · `config set` | Read or change remote config |
| `jobs failed` · `jobs retry` | List or retry failed jobs |

Every verb writes an audit event with `--operator <name>` and a reason. There are no admin HTTP endpoints.

### 16.5 Backups and the restore drill

- **Database.** DigitalOcean takes daily backups and keeps write-ahead logs (WAL), allowing a restore
  to any point in the last 7 days. The WAL is archived every 5 minutes, which meets RPO ≤ 15 min, and a
  restore into a new cluster meets RTO ≤ 4 h.
- **Spaces.** Versioning is turned on through the API. A lifecycle rule expires non-current versions
  after 30 days, so deleted receipts still age out (verify that Spaces supports this rule in Phase 4).
- **Restore drill**, before launch and then quarterly:
  1. Fork the database to a point in time.
  2. Run the smoke queries.
  3. Restore one deleted receipt version.
  4. Record the timings in PROGRESS.md.
  5. Delete the fork.

### 16.6 Monthly cost (USD; prices checked on 2026-12-02; confirmed again before creating anything)

| Item | Development (local) | Staging (from Phase 4) | Production (added in Phase 7) |
|---|---|---|---|
| App Platform API container | — | $5.00 (`apps-s-1vcpu-0.5gb`, 512 MiB; $10.00 if 1 GiB is needed) | $12.00 (`apps-s-1vcpu-1gb`) |
| PostgreSQL | — | $15.00 single node (or $7.00 dev database, if it runs PostgreSQL 18) | $15.00 single node (1 GiB) |
| Spaces | — | $5.00 (250 GiB + 1 TiB transfer, all buckets) | included in the same $5.00 |
| Container registry | — | $0 (free starter tier; verify) | shared |
| Website (static) | — | $0 (App Platform free tier, up to 3 static apps) | shared |
| Postmark | — | $0 (100 emails/month) | $15.00 (Basic, 10,000/month) when volume needs it |
| Sentry · PostHog · Cloudflare DNS · GitHub | $0 | $0 (free tiers) | $0 until the free quotas are exceeded |
| **Monthly total** | **$0** | **$17–25** | **+$27–42 → about $44–67 in total** |

One-time and yearly costs:
- Google Play developer account: $25, one time.
- Domain: about $10–40 a year.
- In v1.1: Apple Developer Program $99 a year, plus Codemagic beyond its free minutes.

Not planned: database high availability (a standby node needs Advanced Edition, from $130/month).
Because the app works offline, a short server outage doesn't stop anyone using it.

## 17. Testing strategy and shared test vectors

### 17.1 Per stack

- **Backend.**
  - Unit tests for Domain and Application, with ≥ 90% line coverage. The CI gate measures **only
    `Kitaab.Domain` and `Kitaab.Application`**, not Api or Infrastructure; those are covered by
    integration tests (owner, Phase 1 plan).
  - Integration tests on Testcontainers PostgreSQL 18: endpoints, EF mappings, migrations (empty
    database, and the previous phase's schema), the **authorization matrix**, and the **sync scenarios**
    from `contracts/sync-protocol.md`.
  - Architecture tests, log-scrubbing tests, and an OpenAPI snapshot check.
- **Mobile.**
  - Unit tests for domain logic, parsers, money and time, and the sync engine against a fake server
    (≥ 90% coverage on domain and sync).
  - Widget tests, and **golden tests** across light/dark × LTR/RTL × text scale 1.0/2.0, for components
    and key screens. Fonts are loaded in tests.
  - **Goldens are Linux-only** (owner, Phase 1 plan), because font rendering differs between Windows
    and Linux.
    - They're generated and compared on Linux only: in CI, or locally in Docker.
    - They're tagged `golden` and skipped on Windows.
    - Updating them takes one action: add the **`update-goldens`** label to the branch's pull request
      (the Update goldens workflow regenerates them on Linux and commits them to the branch; it can also
      be run from the Actions tab once it's on `main`). The bot's commit starts the workflows, but
      GitHub holds them as "Action required": approve the waiting runs in the Actions tab so `mobile`
      compares against the new images (closing and reopening the pull request, or pushing the next
      commit, also works). Or run `mobile/tool/update_goldens.ps1`, which does
      the same in a local Docker container (`mobile/tool/goldens/Dockerfile`: Ubuntu pinned by digest, Flutter
      3.50.1 pinned by its SHA-256; there's no community image for 3.50.1).
    - `GOLDENS_DRY_RUN=1 flutter test test/goldens` runs every golden test on any system, checking that
      each screen builds without an exception, and compares and writes no images (Phase 1).
  - Drift migration tests.
  - Integration tests for onboarding, offline add → sync, guest upgrade and conflict resolution. They
    run on an Android emulator in CI on tags and weekly, and on the reference phone at each phase review.
- **End to end** (from Phase 3): the Dart sync engine against the real API in docker compose, in CI.
- **Performance** (profile builds on the reference phone): startup, entry open and save, 10,000-row
  scrolling, reports, search. Results go in PROGRESS.md each phase.
- **Memory** (ADR-0026): the memory scenario and `mobile/tool/memory_check.ps1` (§3.4) on the 1 GB API 24
  emulator, the 2 GB API 36 emulator and the reference phone, every phase. Results go in PROGRESS.md.
- **Device reach** (ADR-0026): CI checks the APK and AAB for the three ABIs, required features and
  minSdk (§3.4).

### 17.2 Shared test vectors (`contracts/test-vectors/`)

**Format.** One JSON file per suite, described by `schema.json`. Each stack's catalog test enforces the
schema's rules:

```json
{ "suite": "money.rounding", "version": 1,
  "cases": [ { "name": "0.5 rounds away from zero", "input": { "value": "0.5" }, "expected": { "value": 1 } } ] }
```

Errors are written `"expected": { "error": "<code>" }`. The codes are listed in
`contracts/test-vectors/README.md`.

**Runners.**
- C#: xUnit `[Theory]` with `MemberData`. Dart: `test` loops. Both read the files from the repo root.
- `contracts/test-vectors/catalog.json` lists every suite and the stacks that run it.
- A catalog test fails if a suite has no runner in a stack it's marked for, or if a file isn't in the
  catalog.

**Rule for the C# column (approved, ADR-0022):** a suite whose only server-side consumer arrives in v1.1
(the AI tools, the backstop generator) gets its C# runner in v1.1. "Both stacks pass every vector"
(Definition of Done) applies to the stacks marked for that phase.

| Suite | Covers | C# | Dart | From phase |
|---|---|---|---|---|
| `money/rounding`, `money/conversion`, `money/allocation`, `money/limits` | §6.2 rules, exponents 0/2/3, ties, negatives, bounds | ✓ | ✓ | 1 |
| `money/format` | Grouping, decimals on/off, symbols, signs, RTL isolation | — | ✓ | 1 |
| `time/local_date`, `time/periods` | Offsets, month start 1–31 clamping, week starts, year periods. **Names** (ADR-0023): start day 15 vs 16, December → January of the next year, clamped start days 29–31 including 29 Feb, years with start day 16–31 beginning in December, unnamed weeks. Seeded from the table in ADR-0023 | ✓ | ✓ | 1 |
| `ids/uuidv5`, `ids/deterministic` | RFC 9562 vectors, byte order, every deterministic ID kind | ✓ | ✓ | 1 |
| `text/normalize` | norm-v1, including Urdu letter variants and diacritics | ✓ | ✓ | 1 |
| `auth/password_policy` | Length, common-list samples | ✓ | length only | 2 |
| `sync/merge`, `sync/collections` | Three-way per field, delete vs edit, generated base, sets, keyed maps, unit fields | ✓ | ✓ | 3 |
| `sync/rebase` | Pending local changes over incoming server rows | — | ✓ | 3 |
| `validation/*` | §6.11, per entity | ✓ | ✓ | 3–5 |
| `quicktext/parse` | Amount shorthand, Urdu digits, keywords, dates, kinds | — | ✓ | 4 |
| `reports/counting` | §6.8: refunds, fees, transfers, adjustments, pending, net worth | v1.1 | ✓ | 4 |
| `recurrence/expand` | Every frequency, clamping, 29 Feb, ends, skips, pause/resume, window cap | v1.1 | ✓ | 5 |
| `budgets/progress` | Spent, rollover chains, pace, per-day, thresholds | v1.1 | ✓ | 5 |
| `csv/escape` | Formula-injection prefix, quoting, BOM | — | ✓ | 6 |

## 18. Risk register

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | Sync bugs lose or duplicate data | Medium | Critical | Built early (Phase 3); written protocol with scenario tests; test vectors; idempotency at two levels; "never delete without confirmation"; conflict telemetry |
| R2 | Encrypted SQLite fails a requirement (FTS5, 16 KB, speed) | Medium | High | Phase 1 spike with two fallbacks (ADR-0002) |
| R3 | Play closed-test rules (12 testers × 14 days) or policy reviews delay launch | High | Medium | Recruit testers from Phase 5; store assets and declarations first in Phase 7; no SMS permissions in v1 |
| R4 | Solo bandwidth and scope creep | High | High | v1 scope fixed by this plan; vertical slices; each phase ends with a review and a stop |
| R5 | Nastaliq too slow or cramped on low-end phones | Medium | Medium | Phase 1 benchmark; Naskh for dense screens (ADR-0015) |
| R6 | Low-end phone performance and memory (designed for 1–2 GB RAM, ADR-0026) | Medium | High | §15 budgets measured every phase on the reference phone; the memory budget (§3.4) measured every phase on a 1 GB API 24 emulator too; deferred startup; paged lists; SQL aggregation; process-death-safe flows |
| R7 | Pakistan passes a data-localization law | Low–Medium | High | Portable stack (container, plain PostgreSQL, S3 API); lawyer review before launch |
| R8 | Another dependency changes license or goes unmaintained (MinIO, Phosphor and FluentAssertions already have) | Medium | Medium | License gate in CI, pins, ADR-0014, prefer few dependencies |
| R9 | Code-generation version conflicts block upgrades | Medium | Low | One compatible set, upgraded together (ADR-0014) |
| R10 | Guest loses data (phone lost or reset, key lost) | Medium | High | Backup reminders, encrypted backup file, nudges to sign up; DB and key excluded from cloud backup so a restore never produces an unreadable DB |
| R11 | Users logged out on flaky networks | Medium | Medium | 60 s refresh grace (ADR-0012), single-flight refresh |
| R12 | Verification emails land in spam | Medium | Medium | Postmark, SPF/DKIM/DMARC, plain templates, bounce monitoring |
| R13 | Monthly cost creeps up | Low | Medium | Cost table approved before creation, billing alerts, free tiers monitored |
| R14 | Account takeover or data leak | Low | Critical | §15; matrix tests; Phase 7 review |
| R15 | Material decoupling breaks third-party widgets | Medium | Low | `MaterialUiCompatibilityBridge`; checked in Phase 1 |
| R16 | The dev machine stays on a 2021 pre-release Windows build (21996), and the repo stays at `E:\C Work\GitHub\Budget-Tracker` (a path with a space; about 18 GB free on E:), by the owner's choice | Medium | Medium | Install and check tools at the start of Phase 1. **If Docker Desktop/WSL 2 won't install on this build, or the space in the path breaks a build tool (Gradle, CMake/NDK, a Flutter or .NET tool), Claude stops and reports it, and the owner decides then.** Always quote paths in scripts and CI. Keep SDKs and caches on C: (defaults), except the Flutter SDK, which is at `E:\FLutterSDK\flutter` (owner, 2026-12-02) |
| R17 | The final app ID isn't known when Phase 1 starts | Medium | Low | Placeholder ID until it's decided, which must happen before any OAuth client or Play upload (Phase 2) |
| R18 | Someone who can unlock the phone (screen lock, or an enrolled fingerprint or face) resets the app PIN (ADR-0024) | Medium (shared family phones) | Medium | The user decides when turning on app lock: asked once, with the warning shown, default Allow, changeable in Settings > App lock. Offered only with a secure screen lock. A reset is noticeable because the old PIN stops working. With reset off, recovery is sign-in, a backup restore, or erasing (§15.4). **Limit:** if the phone's Google account is shared, or someone can read the account's email, "sign in again" lets that person in too. App lock protects against casual access, not against someone who controls the phone and its Google account; the help page says so |
| R19 | A Flutter release or a dependency drops armeabi-v7a or x86_64, ships native code for only some ABIs, or raises minSdk above 24 (ADR-0026) | Low–Medium | High | The CI ABI check and the manifest merge fail the build. The dependency review checks ABIs first (ADR-0014). Claude stops and asks the owner; no ABI or minSdk is dropped without an ADR |
| R20 | Android 7.0 (API 24) lacks newer root certificates (ISRG Root X1 arrived in 7.1.1), so TLS to the API, Sentry or PostHog fails on the oldest phones | Medium | High | TLS to every endpoint checked on the API 24 emulator (Phase 4 for staging; Phase 2 for Sentry and PostHog). If one fails, its root is bundled for Dart's `SecurityContext` and the network security config |

## 19. Phases and acceptance criteria

The Definition of Done in CLAUDE.md applies to every phase in addition to the criteria below.
Feature IDs refer to the spec.

### Phase 1: Foundations

1. `docker compose -f infra/docker-compose.yml up -d` starts PostgreSQL 18, the local S3 store and
   Mailpit, all healthy. `.env.example` documents every variable.
2. GitHub Actions (backend, mobile, security) is green on the pushed `phase-1-foundations` branch. The
   checks cover:
   - builds with warnings as errors, `dotnet format` and `dart format` checks, a clean `flutter analyze`
   - all tests and coverage gates (.NET: ≥ 90% line coverage of Domain and Application only)
   - license gates, `dotnet list package --vulnerable`, OSV-Scanner, gitleaks
   - the code-generation diff check (D17) and 16 KB alignment of the dev APK's 64-bit libraries
   - the device-reach checks (ADR-0026, §3.4): the dev APK and AAB contain armeabi-v7a, arm64-v8a and
     x86_64 with the same native libraries and no other ABI; no hardware feature is required; minSdk is 24
3. **Backend skeleton:**
   - the 4 projects and module folders, with the architecture tests from §3.3
   - ProblemDetails with `code` and `correlationId`
   - Serilog JSON with a test that denylisted fields never appear
   - OpenTelemetry wiring (exporter off by default)
   - `/health/live` and `/health/ready`
   - options validated at startup (a test shows missing config fails fast)
   - the NFKC startup self-test (§4.4), passing in the `-extra` container image in CI
   - **`GET /v1/config`** served from `admin.remote_config`, with an ETag
   - `contracts/openapi.json` generated on build; Scalar in Development only
4. The initial migration creates the schemas, `reference.currencies` and `admin.remote_config`. The
   migration bundle builds and applies to an empty database in CI.
5. **Flutter skeleton:**
   - flavors dev/staging/prod with their own app IDs, names and API URLs, through
     `--dart-define-from-file`. Placeholder app IDs until the domain is chosen:
     `com.example.kitaab`, `com.example.kitaab.staging` and `com.example.kitaab.dev`. Google Play
     rejects `com.example`, so none can be uploaded by mistake. The Gradle namespace and Kotlin package
     are `kitaab.app` and don't change later (ADR-0019).
   - English and Urdu with a runtime switch and full RTL
   - a go_router shell with 5 tabs and guards
   - Drift v1 with a schema snapshot and migration test
   - global error handling and the crash wrapper
   - the **forced-update screen**, driven by `/v1/config` (widget test plus a manual check)
6. D1 spike results are recorded in ADR-0002, and the decision is final. The spike covers: FTS5 with
   `contentless_delete=1`, the cipher being active, 16 KB alignment, the open time on the reference phone,
   the change in APK size, and a large sort on the encrypted database that writes no plaintext temporary
   file (with `TEMP_STORE=2` confirmed in the Android build too).
7. The Urdu typeface benchmark is recorded in ADR-0015, with a decision for dense screens.
8. **Design system** for direction A, Sukoon (ADR-0025):
   - tokens (light and dark) and the type scale
   - the components needed by Phases 1–2 (at least AmountText, AmountKeypad, CategoryTile,
     TransactionRow, BudgetBar, StatTile, Empty/Error/Skeleton, SyncStatusIndicator, BottomNav,
     SettingsTile, buttons and fields), each in the dev-only gallery with goldens for
     light/dark × LTR/RTL × text scale 1.0/2.0, generated and compared on Linux only (§17.1)
   - a test that re-checks the contrast pairs
9. Money, time, ID and normalization primitives pass the Phase 1 vector suites in both stacks (§17.2).
10. CLAUDE.md Commands are filled in. PROGRESS.md lists every dependency with version, license and reason.
11. **Memory and old phones** (ADR-0026):
    - the memory scenario and `mobile/tool/memory_check.ps1` exist (§3.4)
    - the app runs on the 1 GB API 24 emulator, the 2 GB API 36 emulator and the reference phone
    - the measured numbers are recorded in PROGRESS.md against the §3.4 budget

### Phase 2: Identity and onboarding (F1, F2 without Apple, F3 local part, F4, F36 entitlements, F37 deletion, consent, analytics)

0. **Hangfire** (moved here from Phase 1, owner): the in-process server with PostgreSQL storage, and
   the outbox dispatch job as its first job. The dashboard is local-only.
1. **Email and password**: register, verify, resend, login, forgot/reset, change password, add
   password, change email (new address verified). The password policy includes HIBP with fail-open.
   Responses for existing and unknown emails are the same.
2. **Google sign-in** on Android (the dev client), with the linking rules from §10.2. **The staging
   client moved to Phase 4** (owner, Phase 2 plan, 2026-12-06): the staging flavor can't start until
   staging exists, and its client needs the SHA-1 of the key that signs the staging build.
3. **Tokens and sessions:**
   - ES256 access tokens and refresh rotation
   - the 60 s same-device grace returning the same token, and reuse after the window revoking the
     session (one test for each)
   - listing sessions and revoking one or all; one account per device
   - new-sign-in and security emails in English and Urdu (checked in Mailpit)
4. Rate limits and progressive delays (§10.4), covered by integration tests.
5. Onboarding as in §11.2 (1), **steps 1–4 and 7** (language, currency, number format, account choice,
   analytics consent): every step after currency skippable, no permission prompts. **Moved** (owner,
   Phase 2 plan, 2026-12-06), because they create things that don't exist yet, and storing the choices
   now only to create them later would be code that waits:
   - step 5, starting accounts, to **Phase 3** (the first book and its accounts are created on the
     device there)
   - step 6, the monthly budget, to **Phase 5** (budgets)
   The under-60 s target is timed on the full flow once step 6 exists (Phase 5); Phase 2 times its own
   steps on the development phone.
6. **Guest mode:**
   - the persistent "Not backed up" indicator, whose Back up opens Create account / Sign in
   - **the reminders** (after 7 days and 20 entries, then every 14 days) **moved to Phase 4** (owner, 2D
     plan, 2026-12-18): they count entries, and transactions only exist from Phase 4
   - guests make only `GET /v1/config` calls, which an interceptor test verifies
7. **App lock** (§15.4):
   - PIN, biometrics, timeout, hidden in the switcher, optional screenshot blocking
   - PIN reset with the screen lock (ADR-0024):
     - the one-time question, default Allow, asked only with a screen lock
     - the Settings > App lock switch
     - every "Forgot PIN" branch:
       - reset on, reset off, no screen lock
       - sign-in with the same account keeping unsynced changes; a different account rejected, with
         its session revoked and no old data shown
       - erase, behind two confirmations, showing the count of unsynced changes
       - **moved** (owner, Phase 2 plan, 2026-12-06): **guest restore** to **Phase 6**, because it
         restores the F31 backup file, which Phase 6 creates; **"sync first when online" before an
         erase** to **Phase 3**, because it needs the sync engine
     - tested with a fake `LocalAuthentication` and checked on the reference phone, including that
       `isDeviceSupported()` is false without a screen lock
8. **Entitlements**: the free plan is seeded; `GET /v1/entitlements` works; the client caches it.
9. **Consent and analytics:**
   - consent records and user settings are written locally with sync-queue entries (pushed once
     Phase 3 lands). **In 2D they belong to the install's local owner ID** (the guest ID, made at first
     launch), also after a sign-in, and they stay at sign-out and at account deletion, because they're the
     install's, not the account's (owner, 2D plan, 2026-12-18). Phase 3 re-keys them (Phase 3 item 5)
   - the PostHog client follows §14.1, and a fake transport proves nothing is sent before consent. **The
     client is our own** (capture v1 API, no SDK; ADR-0004 amendment, 2026-12-18)
   - consent is recorded at onboarding's last step and on every change of Settings' "Help improve the
     app" switch: one record each time (`analytics`, `granted`, `policy_version` `draft-2026-12` until the
     privacy policy's first published version in Phase 7)
   - Phase 2 events use only their allowed properties; opting out resets the install ID
10. **Crash reporting** is on by default and has a Settings toggle. A scrubbing test confirms no
    tokens, amounts or emails reach the payload.
11. **Account deletion:**
    - re-auth, then deactivation and session revocation
    - other devices get `auth_account_deactivated` and remove that account's data
    - the purge job runs after 30 days (tested with `FakeTimeProvider`)
    - all of it is audited
12. **Website:**
    - verify-email and reset-password pages (token in the URL fragment), support page, and privacy and
      terms placeholders marked DRAFT
    - `assetlinks.json` for the dev and staging packages
    - built and checked in CI in Phase 2. **Deployment moved to Phase 4** (owner, Phase 2 plan,
      2026-12-06), with the staging hosting, so **App Links verification on the phone moves with it**:
      it needs `assetlinks.json` served from the domain
13. Every new endpoint has authorization tests. No PII appears in logs.
14. **The database error screen's recovery** (carried forward from Phase 1, ADR-0002), reachable for
    every failure reason, including `unexpected`:
    - a damaged key record rebuilt by trying the stored `db.key.*` entries before start fresh is offered
    - set-aside data: restore one as current, or delete it together with its key entry
    - "Sign in to restore from your account": sets the data aside, opens a new database and signs in
    - **moved** (owner, Phase 2 plan, 2026-12-06): **the full resync** after that sign-in to **Phase 3**
      (the account has nothing to pull before the sync engine), and **"Restore from a backup file"** to
      **Phase 6** (the F31 file is created there)

### Phase 3: Books and sync engine (F5 partly, SPEC §9)

1. Books: `GET`, `PUT`, `DELETE` and restore. The membership model has an owner, and editor and viewer
   roles exist in code and tests.
2. The sync protocol in `contracts/sync-protocol.md` is implemented on the server and the device:
   - scopes and `SyncWriter`
   - pull and push, three-way and collection merges, tombstones
   - idempotency (batch key and `changeId`)
   - `410` cursor expiry, the ADR-0011 access rule, the protocol header
3. Proven end to end with accounts, categories, user settings and consent records: **every scenario in
   sync-protocol.md §10 passes**:
   - at the API level, including multi-member cases (owner, editor, viewer, removed member)
   - in the device engine against a fake server
   - in the end-to-end CI job
4. The Sync issues inbox UI handles field conflicts, deletions, rejections and purges.
5. **Guest upgrade**: to a new account (IDs kept), and to an existing account (merge with remapping,
   separate book, or discard with a backup offer).
   - **Added** (owner, 2D plan, 2026-12-18): **a sign-in on a fresh install re-keys the user settings and
     consent records as a guest upgrade does** (sync-protocol §8.9), and "the account's settings win"
     applies there. Why: from 2D every install writes these rows under its local owner ID (the guest ID),
     also after a sign-in, because 2D has no sync to read the account's own rows. A sign-in made during or
     right after onboarding is therefore an upgrade of that install's rows too.
6. **Triggers**: open, foreground, write + 3 s, after push, hourly WorkManager, "Sync now". The lease
   prevents overlapping runs (tested).
7. Seeded categories are created with deterministic IDs when a book is created, and a collision merges
   (tested).
8. Indicative CI benchmark: push of 100 changes p95 ≤ 1 s, pull page p95 ≤ 500 ms. Re-measured on
   staging in Phase 4.
9. The authorization matrix covers every synced entity.
10. **Moved here from Phase 2** (owner, Phase 2 plan, 2026-12-06):
    - **onboarding step 5**, starting accounts from presets with opening balances, creating the first
      book's accounts (skippable); signing in to an account that already has books skips it and goes
      to the initial sync with a progress bar (§11.2 (1))
    - **app lock's erase syncs first when online** (§15.4): pending changes are pushed before the erase;
      if that fails or the phone is offline, the count of unsynced changes is shown
    - **the database error screen's "Sign in to restore from your account" runs the full resync**
      into the new database (ADR-0002 step 4)
11. **The real name, domain and application ID are set before the first Google Play upload** (owner,
    2026-12-12; ADR-0016 amendment). That's a hard deadline: Play never lets the ID change after the first
    upload, and refuses `com.example`. The Google OAuth clients made for the placeholder
    `com.example.kitaab.dev` in 2C are replaced then.

### Phase 4: Ledger core (F9–F13, F15; staging) → **milestone: you use the app daily**

1. **Accounts** (all types, opening balances, credit-card panel, reconcile, archive, include in totals,
   groups, ordering), **categories** (§6.9 defaults with English and Urdu names, subcategories,
   reorder, hide, archive, merge with all references, protected system categories) and **tags**
   (create, rename, merge).
2. **Transactions**: every kind, transfers with fees, refunds, adjustments; edit, duplicate, delete
   with undo; bulk recategorize, tag and delete.
3. **Fast entry:**
   - keypad calculator; the quick-text parser passes `quicktext/` and learns from corrections
   - templates, repeat last, suggestions
   - the entry screen opens in < 300 ms and saves in < 100 ms on the reference phone
4. **Search** (FTS5) and every filter in F10. Results in < 200 ms over 10,000 transactions on the
   reference phone.
5. **Attachments** end to end (§3.5):
   - a test fixture with GPS EXIF comes out clean
   - test photos with EXIF orientation tags 3, 6 and 8 come out **upright** with no metadata, so
     stripping metadata never leaves a receipt sideways (pixel dimensions and a corner-color check)
   - server validation and orphan cleanup work
   - limits are 5 per transaction and 10 MB each
6. 60 fps scrolling through 10,000 transactions on the reference phone.
7. **Staging is deployed after you approve the cost** (§16.6): API, database, Spaces with versioning,
   registry, the deploy pipeline with pre-deploy migrations, and smoke tests. The staging flavor syncs
   on your phone, and on the 1 GB API 24 emulator over TLS (R20).
8. `reports/counting` passes (Dart).
9. You confirm you're using it daily.
10. **Moved here from Phase 2** (owner, Phase 2 plan, 2026-12-06), with the staging hosting:
    - the **website deployed** on the free static tier (built in Phase 2), and **App Links verified on
      the phone** (`assetlinks.json` served from the domain)
    - the **staging Google OAuth Android client** (`<app id>.staging`, the SHA-1 of the key that signs
      the staging build, plus Play's app-signing key if it's installed from a Play track), and Google
      sign-in checked on the staging build
11. **From the 2A design review** (owner, 2026-12-06):
    - one password hash at 210,000 iterations is re-measured on the staging container (CI's CPU isn't
      staging's), and the hashing concurrency limit is checked against it
    - the per-IP rate limits (§10.4) are reviewed against real staging traffic, using the 429-per-class
      metric, because carrier-grade NAT puts many users behind one IP
12. **Moved here from Phase 2** (owner, 2D plan, 2026-12-18):
    - **the guest's backup reminders** (after 7 days and 20 entries, then every 14 days; F3), because they
      count entries
    - **PostHog projects for staging and production**: the Free plan allows one project ("Kitaab dev"), so
      decide between a second project (another organization or a paid plan) and the dev project with an
      environment property (which §14.2 would then list). Staging's `POSTHOG_PROJECT_KEY` is set then

### Phase 5: Planning (F16–F18, F20, F32 local)

1. **Budgets** follow §6.7, and `budgets/progress` passes.
2. **Alerts** fire at the thresholds, at most once per user, budget, period and threshold. A two-device
   scenario test checks this.
3. **Recurring rules and bills** follow §6.6:
   - every schedule, deterministic occurrences, the backlog cap
   - pause and skip; editing one occurrence vs the rule
   - confirm-first bills with upcoming/due/overdue states and Mark paid; variable bills
   - `recurrence/expand` passes; two devices generating occurrences create no duplicates
4. **Debts** follow §6.5. The **Home** screen (F20) is complete, including privacy mode.
5. **Local notifications:**
   - bill, card-due and debt reminders, and budget alerts
   - the Android 13+ permission asked in context; inexact scheduling
   - rescheduling on open and after sync
   - quiet hours and per-type preferences (synced)
6. Testers for Play's closed test are recruited (you, with a list template from me).
7. **Moved here from Phase 2** (owner, Phase 2 plan, 2026-12-06): **onboarding step 6**, the optional
   monthly budget (skippable). With it, the whole onboarding flow (§11.2 (1)) is timed: under 60 s on
   the reference phone (the development phone until the reference phone is available, ADR-0026).

### Phase 6: Insight and data (F21–F23, F29 CSV, F30, F31, F33)

1. **Calendar** (calendar months) with daily totals and day detail. **Reviews** (day, week, month,
   year) use the book's period settings.
2. **Reports** follow §6.8, with table views, previous-period comparison and drill-down. Five years of
   data (about 20,000 transactions) report in ≤ 500 ms on the reference phone.
3. **Insights**: spending spikes, budget pace, upcoming bills, unusually large transactions. All are
   dismissible.
4. **CSV export** (UTF-8 BOM, formula escaping, `csv/escape` passes) through the share sheet.
5. **Local backup and restore**:
   - encrypted with a password; receipts optional
   - restoring on another phone works
   - guests get reminders
6. **Full data export**: a server JSON zip including receipts, as a time-limited link, once a day at most.
7. The complete **Settings** screen (F33), with synced and device-local settings as in §8.
8. **Moved here from Phase 2** (owner, Phase 2 plan, 2026-12-06), because both restore the backup file
   from item 5:
   - **"Restore from a backup file"** on the database error screen (ADR-0002 step 4), for every reason
     it shows, including `unexpected`
   - **app lock's Forgot PIN for guests**: restore a backup file, then set a new PIN (§15.4)
9. **"Download my data first" in the delete-account flow** (SPEC F37, §11.2 wireframe 10; owner, 2C plan,
   2026-12-12): 2C's delete flow ships without it, because nothing can be exported before item 6. Phase 6
   adds the button, which starts item 6's export before the re-authentication.

### Phase 7: Hardening and launch (Android) → v1

1. **First:**
   - the app icon, and an English and Urdu store listing with screenshots in the chosen direction
   - drafts of the privacy policy and terms (and a request for legal review)
   - the Data safety form and App content declarations, drafted from §15.3
   - **the closed test starts** with ≥ 12 testers for 14 continuous days
2. **Production is created after you approve the cost**, deploys through the manual workflow, and
   point-in-time recovery is verified.
3. A security review against ASVS L2 and MASVS (L1 + L2 storage and authentication). Every finding is
   fixed, or accepted with an ADR.
4. The §15 performance targets are met on the reference phone: cold start ≤ 4 s, entry ≤ 300 ms,
   save ≤ 100 ms, 60 fps with 10,000 rows, reports ≤ 500 ms, download ≤ 30 MB. The full memory scenario
   stays within the §3.4 budget on the 1 GB API 24 emulator and the reference phone (ADR-0026).
5. **Accessibility** (TalkBack labels, 200% text, contrast, 48 dp targets) and **RTL** QA pass, and a
   native speaker has reviewed the Urdu.
6. **Operations:**
   - the admin CLI is complete and audited
   - monitoring and alerts are live (§16.3)
   - the success-metrics dashboard (§14.4) exists
   - the restore drill is done and recorded
   - a sync load test at 5× the expected first-year peak (about 50 sync cycles/s for 15 min) meets the
     p95 targets, or names the first bottleneck along with a fix
7. Help and FAQ in English and Urdu, the feedback form, and the rate-app prompt.
8. Production release with a staged rollout (10% → 50% → 100%). Android vitals are watched, and
   crash-free sessions stay ≥ 99.5%.

### v1.1 (each sub-phase gets its own plan, tests and release)

CLAUDE.md's default order, with team books first:

- **iOS** is its own sub-phase (ADR-0001). It starts once the owner has an iPhone, and the owner
  chooses its position then. It covers: the Apple developer account, Codemagic, Sign in with Apple (plus
  token revocation), Apple's private email relay, the privacy manifest, the App Store listing,
  TestFlight, and the iOS 64-notification limit (F32).
- Items 1–11:
  1. team books
  2. multi-currency
  3. XLSX and PDF export
  4. notification auto-entry
  5. SMS auto-entry, after Play approval
  6. AI gateway and AI entry
  7. statement import
  8. AI assistant
  9. split books and settle-up
  10. subscriptions
  11. cash-flow forecast

## 20. Owner setup timeline

| When | What you need to do | Cost |
|---|---|---|
| Before Phase 1 | Install the tools from the Phase 0 list (on the current Windows build; the repo stays at `E:\C Work\GitHub\Budget-Tracker`) · send the reference phone model. The GitHub repo exists, and you push with GitHub Desktop. The app ID uses a placeholder until Phase 2 | $0 |
| During Phase 1 | Sentry account in the EU region (free Developer plan). Optional until staging | $0 |
| Phase 1, stop point 2 | Android Studio with SDK 36 and two emulators for the memory test (ADR-0026): Android 7.0 (API 24) x86_64 with 1 GB RAM, and Android 16 (API 36) x86_64 with 2 GB RAM. Claude gives the exact steps then. Plus the reference phone with USB debugging | $0 |
| Before Phase 2 | Buy the domain and put DNS on Cloudflare · Google Cloud project with OAuth clients (web, plus Android dev/staging with debug SHA-1) · PostHog Cloud EU project (free) | Domain about $10–40/yr |
| Phase 2, as planned (owner, 2026-12-06; replaces the row above) | GitHub CLI with a read-only fine-grained token, used only to read CI (before 2A's first CI run) · the domain and app name, PostgreSQL 18 and Mailpit installed natively (no Docker), the Google web client and the Android dev client with the debug key's SHA-1 (before 2C) · the PostHog EU project key (before 2D) · the Sentry DSN and the `SENTRY_AUTH_TOKEN` Actions secret (2F). The staging Google client moves to Phase 4 | Domain about $10–40/yr; the rest $0 |
| Phase 2, as planned (owner, 2026-12-12; replaces the row above) | GitHub CLI with a read-only fine-grained token, used only to read CI (before 2A's first CI run) · the domain and app name, the local services (PostgreSQL 18, SeaweedFS and Mailpit) from docker compose (`infra/docker-compose.yml`) with Docker Desktop, the Google web client and the Android dev client with the debug key's SHA-1 (before 2C) · the PostHog EU project key (before 2D) · the Sentry DSN and the `SENTRY_AUTH_TOKEN` Actions secret (2F). The staging Google client moves to Phase 4 | Domain about $10–40/yr; the rest $0 |
| Phase 2, 2C (owner, 2026-12-12; amends the row above) | Before 2C's Google work: the Google web client and the Android dev client for the placeholder `com.example.kitaab.dev` with the new debug key's SHA-1 (ADR-0016 amendment). **The domain and app name move to Phase 3** (next row) | $0 |
| Phase 2, 2D (owner, 2026-12-18) | Done before 2D: the PostHog Cloud EU project "Kitaab dev" on the Free plan (one project, 1-year retention, usage capped, no card; "Discard client IP data" on; web autocapture, heatmaps, web vitals and session replay off; nothing connected). Its public project key (`phc_…`) is given at 2D stop A. Never needed: a personal API key (`phx_…`) or a project secret key. Staging and production projects: a Phase 4 decision | $0 |
| Phase 3 | **Before the first Play upload: the app name, the domain and the real application ID** (hard deadline, ADR-0016 amendment; the Google clients are then replaced) · Google Play Console individual account and identity verification (takes days) · generate the upload keystore and keep it safe (it becomes a GitHub secret) | $25 one time |
| Phase 4 | DigitalOcean account with a billing alert · approve the staging cost · Postmark account when real email is needed · the website on the free static tier (moved from Phase 2) · the staging Google OAuth Android client (moved from Phase 2) · the PostHog staging and production projects, decided (moved from 2D; §19 Phase 4 item 12) | §16.6 |
| Phase 5 | Start recruiting 12+ closed testers | $0 |
| Phase 7 | Approve the production cost · lawyer review of the privacy policy and terms · native Urdu reviewer · a support inbox (e.g. Cloudflare Email Routing to your Gmail) | §16.6, plus legal fees |
| Before Phase 2 (again) | Choose the domain, which fixes the real app ID | — |
| v1.1 | Firebase projects (FCM), Anthropic API key, RevenueCat. For the iOS sub-phase, when you have an iPhone: Apple Developer Program, Codemagic | Decided per sub-phase |

## 21. Open items

### 21.1 Owner questions

All closed. Phase 0 was approved on 2026-12-02, and every answer is recorded in §2.3:
- visual direction A (ADR-0025)
- PIN reset as a one-time, default-on choice (ADR-0024)
- the SPEC §14 audit-retention line (ADR-0020)
- the three review interpretations: year names, the CLAUDE.md wording, the `noble` `-extra` image

New questions start in each phase's plan.

### 21.2 To verify, by phase

- **Phase 1:**
  - Docker Desktop with WSL 2 installs and runs on Windows build 21996 (R16; if not, stop and ask the
    owner)
  - every build tool works with the repo path `E:\C Work\GitHub\Budget-Tracker`: dotnet, Flutter,
    Gradle, CMake/NDK, build_runner, docker compose (R16; if not, stop and ask the owner)
  - SQLite3MultipleCiphers: FTS5, license (**host part verified in step 12**, ADR-0002); 16 KB alignment,
    open time on the phone (stop point 2)
  - device reach (ADR-0026): the three ABIs in the real APK and AAB, the `aapt2` feature list, minSdk 24;
    the app starts and runs on the 1 GB API 24 emulator; the first memory measurement against §3.4.
    armeabi-v7a runs on no emulator, so it stays unverified until a 32-bit phone is tested
  - `material_ui` bridging for fl_chart, table_calendar, go_router and sentry_flutter
  - oasdiff support for OpenAPI 3.1 (otherwise emit 3.0)
  - Drift's `make-migrations` command
  - the NFKC self-test passes in `aspnet:10.0-noble-chiseled-extra` (tags confirmed on MCR in Phase 0)
  - FTS5 `contentless_delete=1` in the sqlite3mc build (SQLite ≥ 3.43.0)
  - `swagger_parser` models-only output
  - current GitHub Actions free allowance for private repos
  - Sentry EU region at sign-up
  - SeaweedFS SigV4 presigned PUT and GET behave like Spaces (otherwise RustFS, ADR-0018)
- **Phase 2:**
  - posthog_flutter 6.x stability and stripping default properties; PostHog retention setting (2D).
    **Checked 2026-12-18** (pub.dev, posthog.com, Maven Central):
    - **Stability**: 6.5.1 (MIT) wasn't marked experimental, but 6.0.0 was 24 days old, with 12 releases since.
    - **Default properties**: no option strips them. Only `beforeSend` can, and it misses events the native
      SDK starts itself.
    - **Android**: `posthog-android` comes as a version range.

    So the SDK isn't used (ADR-0004 amendment): our own client sends only the allowed properties.
    **Retention**: the Free plan keeps 1 year (owner), within "12 months at most". Whether "Discard client IP
    data" also stops GeoIP is checked on the phone at 2D stop B
  - **Postmark SMTP message streams and retention: checked 2026-12-06** (postmarkapp.com SMTP, tracking
    and pricing pages). Over SMTP the stream is chosen with `X-PM-Message-Stream`; without it Postmark
    uses the server's default transactional stream, `outbound`. Authentication: the Server API token as
    user name and password, or a per-stream SMTP token; `smtp.postmarkapp.com`, ports 25, 2525 or 587,
    STARTTLS. Link tracking `None` is the default for every server and message (`X-PM-TrackLinks`
    overrides per message); open tracking is added only with `X-PM-TrackOpens: true` or a server
    setting. We send `X-PM-Message-Stream: outbound`, `X-PM-TrackLinks: None` and no open tracking.
    Retention: 45 days by default; 7–365 days is a paid add-on on Pro plans and above (§15.3). Free plan:
    100 emails a month; Basic $15/month for 10,000
  - **HIBP range API terms: checked 2026-12-06** (haveibeenpwned.com/API/v3 and /Passwords). Free, no API
    key or subscription; "no licencing or attribution requirements on the Pwned Passwords API" (welcomed,
    not required); no rate limit on that API; `Add-Padding: true` pads every answer to 800–1,000 lines,
    padded lines having count 0; SHA-1 is the default mode; a User-Agent isn't required but identifying
    the application is recommended (we send a generic one with no personal data). We'll name HIBP on the
    About page anyway
  - `google_sign_in` 7.x server client ID flow (2B): **server side checked 2026-12-07** (Google's
    "Verify the Google ID token" and OpenID Connect pages, and Android's Credential Manager pages):
    `iss` in both forms, `aud` = the web client passed to `setServerClientId`, RS256 keys from the
    discovery document's `jwks_uri`, and `email_verified` shown both as `true` and `"true"`. Not
    documented: what `azp` holds in that flow. **The app side and `azp` were checked on the phone in 2C**
    (2026-12-14): a real token passed the rule
- **Phase 4:**
  - AWSSDK.S3 checksum settings against Spaces
  - Spaces versioning and non-current version expiry
  - DOCR free tier; the dev database's PostgreSQL version
  - DO encryption at rest
  - Lucide icon names (§6.9)
  - flutter_image_compress EXIF auto-rotation on the reference phone (the orientation fixtures)
- **Phase 7:**
  - DigitalOcean uptime checks' free allowance
  - Play Console requirements for individual accounts at that time
