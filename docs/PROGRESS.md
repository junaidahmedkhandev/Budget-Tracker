# Progress log

## ▶ Resume point (read this first)

- **Current state (2026-12-19): 2D (onboarding) is under way** on `phase-2-app-onboarding`, created from `main` at
  `4b35b53` (the merge of PR #22, the Dependabot branch `build/deps-2026-12`; `main`'s CI #62 and security #81 green).
  **The 2D plan was approved by the owner on 2026-12-18**, with answers and additions: it's under "2D plan" below,
  and its progress table is "2D progress". **Pushes 1 and 2** (the plan and the records, draft PR #24; local data,
  Drift schema 2) were approved; **push 3** (onboarding, the guard, guest mode, the Settings rows, the
  Transactions label, goldens) was approved, and stop A done (the PostHog key in `config/dev.json`). **Push 4**
  (analytics, and the owner's Urdu fixes) was approved, with `.gitleaks.toml`'s exception kept as it is. **Push 5**
  (entitlements, the overlays, the onboarding device test, `memory_check.ps1`) is pushed and waits for the
  owner's review.
- **2A, 2B and 2C are merged**: 2B1 as PR #10 (`a25e9c2`), 2B2 as PR #11 (`2d5accb`), 2C as PR #12 (`12f0c36`). The
  rebuilt aspnet image is PR #21 (`7a697cf`), the Dependabot updates PR #22 (`4b35b53`).
- **`build/deps-2026-12b` is PR #25** (Mailpit v1.35.1, SeaweedFS 4.58, Scalar.AspNetCore 3.6.0 + MailKit 5.1.1 +
  AWSSDK.S3 4.1.100.1, sqlite3 3.9.3), opened by the owner. **It isn't merged before #18's phone check**, which opens
  2D's stop B ("2D plan", "The Dependabot branch").
- **Next step**: the owner reviews push 5. **Stop B** (the phone session, "2D plan", "Pushes and stops") starts
  only when the owner says so; what to prepare and the order of its steps are in push 5's report.
- **Watch: Home's memory**, measured again at the end of 2D with `tool/memory_check.ps1` (owner, 2026-12-16): 92.8 MiB in
  Phase 1, 99 at stop C, 104 at stop C2, of a 110 MiB budget (`Code` +4.1 and `Private Other` +4.0 are most of it).
- **Open item: the "Transactions" tab label wraps** as "Transaction / s" at 360 dp (English; seen in the goldens,
  older than push 6d; owner, 2026-12-15). **Fixed in 2D push 3** (`0e33534`, "2D push 3"); seen on the phone at
  stop B.
- **Open item (Phase 4): PostHog projects for staging and production.** The Free plan allows one project, "Kitaab
  dev" (owner, 2026-12-18), so PLAN §14.1's separate projects are decided in Phase 4 (PLAN §19 Phase 4 item 12).
- **The rules for every push**: after it Claude reads CI with `gh`, reports and stops for the owner's review. Never
  merge, never force-push, new commits only (no amend).
- **Open item: CI's licence gate doesn't check Android (Gradle) libraries** (ADR-0030, owner 2026-12-14). It
  checks NuGet and Dart packages only. A Gradle licence check is a follow-up, not built in 2C; until then, every
  plugin update that changes the Android dependency tree is checked by hand (ADR-0014 amendment).
- **At the start of every session and every push** (owner, 2026-12-09): read the MCR digest of
  `mcr.microsoft.com/dotnet/aspnet:10.0.16-noble-chiseled-extra`. `backend/Dockerfile` pins
  `d423e62c…` since PR #21 (2026-12-16), which fixed the image scan (CVE-2026-136270 in `libc6`, red since "CI #30 on
  push 2c"). Read the SDK image's digest (`mcr.microsoft.com/dotnet/sdk:10.0.405-noble`, pinned at `8e275ae1…`) too, and
  say in the report whether either changed.
  **Where the new digests go** (owner, 2026-12-14): never on a feature branch. When the aspnet digest changes,
  both digests go into one `build(deps)` change on a branch `build/aspnet-rebuild` made from `main`, for its own
  PR (the owner opens it). The SDK digest alone changing pins nothing.
  - The SDK digest changed twice during 2C (`aff8e563…` → `90e7fd8e…` → `8e275ae1…`) and was pinned only with the
    aspnet rebuild.
  - It changed again by 2026-12-18 (`8e275ae1…` → `75e4e163…`; aspnet unchanged at `d423e62c…`), so nothing was pinned.
    Read again at the start of 2D (2026-12-18): both unchanged since (aspnet `d423e62c…`, SDK `75e4e163…`).
- **GitHub CLI**: installed (2.106.1) and signed in with a **read-only token** (owner, 2026-12-12), but not
  on the PATH of Claude's shells. Claude runs it as `"C:\Program Files\GitHub CLI\gh.exe"`, and only to read
  CI. If it can't read CI, tell the owner, who sends the log zip.
- **Docker Desktop** (4.102.0, WSL 2, memory capped at 6 GB; installed 2026-12-12) is a **per-user install**
  (`%LOCALAPPDATA%\Programs\DockerDesktop\Docker Desktop.exe`) that **doesn't start on its own**: if `docker`
  can't connect to `dockerDesktopLinuxEngine`, start it and wait for the engine. Run the Docker checks one at a
  time (the rule "Run the Docker checks locally before every push…" under "Phase 1 plan", "Decisions in the approved plan").
- **PBKDF2 timing (PLAN §10.2's requirement: the CI's time for one hash at 210,000 iterations)**,
  recorded 2026-12-07 from PR #9's CI run summary ("Password hashing"), copied exactly by the owner:
  `One PBKDF2-HMAC-SHA512 hash at 210,000 iterations: median 109 ms of 5 (4 processors, Unix)`.
  This is CI's CPU, not staging's: staging measures again in Phase 4 (PLAN §19 Phase 4).

### 2D progress (branch `phase-2-app-onboarding`)

| Push | Contents | Local checks | CI |
|---|---|---|---|
| 1 | The approved 2D plan (below) and its records: the PostHog project (fact A), ADR-0004's amendment (our own client on capture v1, legacy `/batch/` as the fallback), PLAN §4.3 (`posthog_flutter` "Not used (2D)"), §14.1 (the project, the transport, the `lib/` scan test as the CI rule), §19 Phase 2 items 6 and 9, Phase 3 item 5 and Phase 4 item 12, §20 and §21.2. MCR digests unchanged at the start (`d423e62c…`, `75e4e163…`) | the invisible-character check, `ci_changes_test.sh` | see the log |
| 2 | Local data, Drift schema 2: `user_settings`, `consent_records`, `sync_queue` (PLAN §8's columns and indexes) and `analytics_events`, with the server's value checks; the 1 → 2 step from `make-migrations`, with a data test. The local owner ID (`guest.id`, UUIDv4) and `telemetry.install_date`, made by `LocalData.prepare` before the first frame, which also moves schema 1's `ui.language` into `user_settings`. `SyncQueueWriter` (create and update, §8.1's coalescing), `UserSettingsRepository` (row and entry in one transaction), `ConsentLog` (`draft-2026-12`), the settings controller, `AppLocale` on it, and `moneyFormatOptionsProvider`. Decisions under "2D push 2". MCR digests unchanged | format, analyze, generated code, `flutter test` (1,015), the coverage gate (99.7%), goldens in Docker (byte-identical) and the dry run, the invisible-character check, the script suites | see the log |
| 3 | Four commits. **`0b85871`**: onboarding steps 1–4 and 7 (`lib/features/onboarding`: language, currency with the searchable list and eight Urdu names, number format with live samples, account, "Help improve the app"); the onboarding guard after forced update (`Routes.beforeOnboarding`); guest mode (the "Not backed up" `HeaderChip` on the four tabs and its sheet; `GuestAllowListInterceptor`, first in the API client, refusing a signed-out call that isn't public as `guest_call_refused`); Settings' Number format row and "Help improve the app" switch (one consent record per change); `AnalyticsConsent`, `ChosenCurrency`, `OnboardingCompleted`, `currencyTableProvider`; `ChoiceTile` and `HeaderChip` in the gallery; 35 new strings. **`0e33534`**: the Transactions label (its own commit). **`317fc44`**: Lucide's X for full-screen dialogs. **`d5394db`**: the goldens. Decisions under "2D push 3". MCR digests unchanged | format, analyze, generated code, `flutter test` (1,082), the coverage gate (99.7%), goldens in Docker (536) and the dry run, **`--tags api` against compose (9)**, the invisible-character check, the script suites | see the log |
| 4 | Three commits. **`6b0ed1b`**: stop A, the PostHog project key in `config/dev.json` (`POSTHOG_PROJECT_KEY`; staging and prod empty), `AppConfig` accepting only `phc_…` or empty, `.gitleaks.toml`'s narrow exception, and the Google config error's lost interpolations. **`f15d33a`**: the owner's three Urdu fixes and the 14 RTL goldens that show them. **`f7a9c3a`**: the analytics client (`lib/core/analytics`: events, queue, capture v1 transport, `Analytics`, providers), its wiring (startup step 3, sign-ins, Settings, onboarding, forced update), `AnalyticsConsent` moved to `core/analytics`, the crash backend's `capture` renamed `report`, `readOsMajor`, and the tests. Decisions under "2D push 4". MCR digests unchanged | format, analyze, generated code, `flutter test` (1,152), the coverage gate (99.7%), goldens in Docker (536; 14 changed) and the dry run, **`--tags api` against compose (9)**, **gitleaks 8.30.1 over the history (301 commits, none)**, the invisible-character check, the script suites | see the log |
| 5 | Two commits. **`03c5164`**: `integration_test/onboarding_flow_test.dart` (a guest's steps 1–4 and 7, each timed, "No, thanks"), the memory scenario marking onboarding done itself, `memory_check.ps1` reading the screen once for `nav.home` before it measures (with its fixtures), and the semantics identifiers `nav.<id>` and `onboarding.step`. **`6f2c4fe`**: entitlements (`core/entitlements`, startup step 5, cached per account, removed at sign-out and deletion), `CurrentRemoteConfig`, the maintenance banner above the tabs and the sign-in screens (`MaintenanceFrame`; the config, or a `503 service_maintenance` until the next config), Home's notices (`features/notices`; dismissible except `critical`, pruned), `NoticeBanner`'s dismiss button, 2 new strings, the tests and 24 new goldens. Decisions under "2D push 5". MCR digests unchanged | format, analyze, generated code, `flutter test` (1,195), the coverage gate (99.7%), goldens in Docker (560; 24 new, the `NoticeBanner` component's 8 changed, the rest byte-identical) and the dry run, **`--tags api` against compose (10)**, the memory parser test (8, Windows PowerShell), the invisible-character check, the script suites | see the log |

**2D push 5: decisions and what to know**
- **The current remote config** (`CurrentRemoteConfig`): the cached config from the first frame, then each answer
  of `GET /v1/config`. Every answer notifies, a `304` included, so "until the next config says maintenance is off"
  hears a `304` too. `ForcedUpdate.refresh` reports each answer to it.
- **Maintenance** (`core/config/maintenance.dart`): on while the current config says `maintenance.active`, or after
  any call answered `503` with the code `service_maintenance`, until the next config. A 503 keeps the config's
  message when one shows. Other 503s (`config_unavailable`, `auth_provider_unavailable`, a bare 503) don't count.
  - **The banner**: `MaintenanceFrame` puts it above the tabs (the shell) and the sign-in screens (sign in,
    create account, forgot password, check email, paste link, the email-link pages); not onboarding or the
    forced-update screen. It shows the server's message in the app's language (or the other one when empty),
    else our own text. The tree keeps its shape, so the open screen keeps its state when the banner comes and
    goes; with the banner, the screen below no longer pads for the status bar.
  - **The server only sends `service_maintenance` for a bare 503** (`ProblemCodes`); nothing returns one today. At
    stop B the 503 path can't be produced against the real API without a code change, so it's covered by tests,
    and stop B checks the config's maintenance.
- **Notices** (`features/notices`): Home shows the current config's notices in order, one `NoticeBanner` each
  (`info` and unknown severities as info, `warning`, `critical` in the error tone). `info` and `warning` get a
  dismiss button (Lucide's X, "Dismiss"); `critical` doesn't, and shows even if its ID was dismissed before.
  Dismissed IDs are in `notices.dismissed` (a sorted JSON list), pruned when the config no longer sends them (the
  setting is removed when none are left); a damaged setting shows the notices again.
- **Server text is plain text**: `serverTextIsolate` removes every directional control character (U+200E,
  U+200F, U+061C, U+202A–U+202E, U+2066–U+2069) and wraps the rest in a first-strong isolate.
- **Entitlements** (`core/entitlements`): `freePlan` (`free`, no features, no quotas) for a guest, never fetched.
  Signed in, `GET /v1/entitlements` runs at startup step 5 (after the remote config) and after each sign-in; the
  answer is cached with the account's ID in `account.entitlements`, so another account's cache is ignored. At
  sign-out and account deletion (both end in `SignedOut`) the state goes back to the free plan and the cache is
  removed; a signed-out start removes one left behind. An answer that arrives after a sign-out is dropped (the
  session generation). Offline or refused, the cache (or the free plan) stays. `AuthApi.entitlements()` makes the
  call; the `api` test reads the free plan from the real API.
- **`NoticeBanner`** gains `onDismiss` (a close button at its end); the gallery has a dismissible sample.
- **The device tests**:
  - **`integration_test/onboarding_flow_test.dart`**: a guest's steps 1–4 and 7 in profile mode, "No, thanks" at
    step 7; it times the start to step 1 and each step from the tap to the next step on screen, and reports them
    (`stepMs`, `totalMs`) in `build/integration_response_data.json`. It checks the consent was recorded as no and
    that no install ID exists. No time budget is asserted: PLAN's under-60 s is for the full flow in Phase 5.
  - **The memory scenario** marks onboarding done in the app's own database before `app.main()`
    (`integration_test/support/onboarding_state.dart`, which the onboarding test also uses to reset it).
- **`memory_check.ps1`**: after the install, it starts the app once, reads the screen with `uiautomator dump` (no
  taps) and goes on only when it finds `nav.home`. With `onboarding.step`, or neither (unreadable, risk R8), it
  stops with "Onboarding is showing. Finish it once on the phone (choose 'No, thanks') and run the script again."
  `flutter drive` uninstalls the app after the scenario, so every run needs that once. `-ScreenFile` prints what a
  dump shows; the parser test has three fixtures (Home, onboarding, unreadable).
- **Semantics identifiers**: each nav destination is a node named `nav.<id>`, and onboarding's body
  `onboarding.step`; a widget test checks both screens.
- **Tests**: maintenance (config, 503, other failures, the next config both ways, a 304), notices (order,
  severities, dismiss, critical, pruning, damaged setting), entitlements (guest, fetch and cache, offline, another
  account, damaged, sign-out, deletion, leftover cache, sign-in, a late answer), the banners on screen (notices en
  and ur, dismiss, maintenance on every tab, the server's Urdu message, the sign-in screens, not onboarding, the
  open screen kept), startup step 5 signed in and out, the identifiers, `serverTextIsolate`, and goldens for
  `home_notices`, `home_maintenance` and `sign_in_maintenance`.
- **New strings** (machine-drafted Urdu): `actionDismiss` and `maintenanceDefault`. No new dependencies.

**2D push 4: decisions and what to know**
- **Stop A** (owner, 2026-12-19): the "Kitaab dev" project key is `POSTHOG_PROJECT_KEY` in `mobile/config/dev.json`;
  `staging.json` and `prod.json` have it empty until Phase 4. It's public (it ships in the app). `AppConfig` accepts
  only `phc_…` or empty, and its error never quotes the refused value. Tests and CI pass no defines, so no key, and
  every test's transport is a fake.
- **The secret scan**: gitleaks' `generic-api-key` reports the dev key by its entropy (checked locally with
  gitleaks 8.30.1, CI's version). **`.gitleaks.toml`** keeps every default rule and allows only that rule, only in
  `mobile/config/*.json`, only for a `phc_…` value. Checked both ways: the real `dev.json` passes; a `phx_…` value in
  a config and a `phc_…` value in another file are still reported (PLAN §14.1).
- **The client** (`lib/core/analytics`): our own on capture v1 (ADR-0004 amendment). The body is gzipped and every
  required header is sent (`PostHog-Request-Id` the same on every retry, `-Attempt` from 1, `-Request-Timestamp`,
  `-Sdk-Info: kitaab/<version>`). The queue is the `analytics_events` table (1,000 at most, the oldest dropped).
  It flushes at 20 events, every 30 s in the foreground, and when the app is hidden. A batch holds at most 50 events.
- **What the answers do**:
  - **Delivered**: each event's `drop`/`warning`/`ok` removes it. Its `retry`, or an event missing from
    `results`, keeps it for the next attempt.
  - **Retry**: 404, 408, 429 (honouring `Retry-After`), 5xx and network errors keep the batch. The backoff is 30 s
    doubling to 10 min, with up to 25 % jitter.
  - **Dropped**: any other status drops the batch (only the status is printed, in debug builds). A batch is also
    dropped after 10 attempts.
- **Opt-out** bumps a generation: a flush or an event in flight when the user says no is dropped, never re-queued.
  `launch(consented: false)` at startup also removes an install ID and queue left by an opt-out that didn't finish.
- **Only 2D's six events exist** in the sealed hierarchy; later ones come with their features (PLAN §14.1). Features
  report through named methods on `Analytics`, so `capture(` appears only in the module. **The crash backend's
  `capture` is now `report`**, so the scan rule needs no exception.
- **`AnalyticsConsent` moved** from `core/settings` to `core/analytics`; choosing yes starts the client, and no stops it.
- **Event choices**:
  - **`settings_changed`** comes from the controllers, only when the value changes. Before consent it's a no-op, so
    onboarding's own choices (language, number format) aren't sent.
  - **`sign_up_completed`**: Create account's automatic sign-in counts as a sign-up, and so does a Google sign-in
    that created the account (the server's `isNewAccount`). `from_guest` is true when onboarding was already
    complete before the sign-up.
  - **`onboarding_completed.auth_method`** names the sign-in made during onboarding (kept in memory only), and is
    left out when a signed-in user's method isn't known in this run.
  - **`forced_update_shown`** is sent once per app session, also when analytics starts after the screen showed.
  - **`app_opened`**: `cold_start: true` at launch (startup step 3, after the session); `false` when the app comes
    back from hidden, not from "inactive" (pulling down the notification shade doesn't count).
- **`os_major`** comes from `device_info_plus` (already a dependency) on Android; it's left out when unknown.
  `days_since_install` counts from `telemetry.install_date`, capped at 365.
- **Fixed on the way**: `AppConfig`'s Google client error had lost its interpolations (it now names the expected
  suffix and the config file); a test covers it.
- **Tests**: the §14.3 table test; the transport against the documented formats (URL, headers, gunzipped body,
  results, every status); the client (consent gate, no key, install ID v4 kept, deleted and renewed, common
  properties, flush, batch, retry with the same request ID, backoff and `Retry-After`, per-event retry, drops,
  attempts, opt-out in flight, the queue cap); the `lib/` scan; the app-level flows (onboarding yes and no, the
  Settings switch both ways, settings and sign-in events, forced update); startup step 3 with and without consent;
  `os_major`; and the install ID never surviving the crash scrubbing.
- **Urdu**: the owner's three fixes (`onboardingSignedInAs`, `consentNeverIncluded`, the same phrase in
  `settingsShareUsage`) are in, under "Urdu reviewed by the owner". No new strings and no new dependencies.

**2D push 3: decisions and what to know**
- **Only step 3 has a Skip button.** Step 4's "Start without an account" is its skip (PLAN §11.2 wireframe 1), and
  step 7 has none (addition 2). The steps count to 5 in Phase 2 ("Step 2 of 5").
- **Analytics' effects and events are push 4's.** Push 3 records the choice (a consent record and
  `telemetry.analytics`) from step 7 and from the Settings switch; the client, the install ID and the events
  (`onboarding_completed`, `settings_changed`, …) come with push 4.
- **The guest allow-list rule**: signed out, only calls marked public (`authSkipExtra`: the config call and the
  auth calls the user starts) leave the phone; anything else fails locally with `guest_call_refused`. A widget test
  runs a guest's whole run (onboarding, every tab, Settings, a language change) and records only `GET /v1/config`;
  the `api` test's device stack now includes the interceptor, and a guest's `/v1/me` stops on the phone while its
  config call reaches the API.
- **The guest indicator is a header chip** in each tab's app bar ("Not backed up", icon and text), not a bar of
  its own. Tapping it opens a sheet with Create account and Sign in.
- **`onboarding.currency`** (`ChosenCurrency`) is read by Settings' number-format samples, and by Phase 3 for the
  first book.
- **The Transactions label**: Material's `NavigationDestination` takes a `String` drawn by a private builder, and
  caps the labels' text scale at 1.3, where "Transactions" needs 97.6 dp of its 72; no theme font fixes that
  without shrinking every label to about 8.8 px. `AppBottomNav` wraps each destination in `_OneLineLabel`, which
  lowers only that destination's text scale, just enough to fit: "Transactions" is drawn at 11.2 px (1.0x) and
  11.3 px (from 1.3x), visibly smaller than its neighbours at large text; every Urdu label fits at full size.
  This is the plan's scale-down fallback, done through the text scale rather than a `FittedBox`, so Material's
  destination, semantics and indicator stay.
- **Found while testing, fixed**: `HeaderChip`'s `excludeSemantics` also dropped the tap action (TalkBack couldn't
  activate it); `ChoiceTile`'s checked and group flags sat on an empty node apart from its label and tap (now one
  merged node); the currency picker's close button was Material's `Icons.close` (the theme now gives Lucide's X).
- **Goldens to know**: Home's and More's own goldens are taken before the session loads, so they show no chip;
  `home_guest` and `guest_backup_sheet` show it. In the currency list, the symbols of AFN (؋), AMD (֏) and AZN (₼)
  aren't in Inter and draw as boxes in the goldens, which have no font fallback; the phone falls back to its system
  fonts (checked at stop B).
- **Tests**: `pumpApp`, `pumpAccountApp` and `createTestContainer` start onboarded (`onboarded: false` for the
  guard). `currencyTableProvider` loads with `cache: false`: `rootBundle`'s cached future, made in one widget
  test's fake-async zone, never completed in the next.
- No new dependencies. All 35 new Urdu strings are machine-drafted ("Machine-drafted Urdu awaiting native
  review").

**2D push 2: decisions and what to know**
- **The language moves at startup, not in the migration.** The plan said the 1 → 2 migration moves `ui.language`
  into `user_settings`. It's `LocalData.prepare` (every start, before the first frame, one transaction) instead:
  new and upgraded databases take the same path, and the new row gets its UUIDv5 ID, its timestamps and its
  `create` entry from the same code as every later change. The migration only creates the tables and indexes.
- **The install date of an install from before 2D** is the date of its first start after the update (nothing
  older records it), so `days_since_install` counts from there.
- **No `user_settings` row until the first change.** The defaults apply until then, and the language falls back to
  the phone's, as before. The first change (or the language move) creates the row and its `create` entry.
- **The queue writer** handles what 2D writes: `create` and `update`, with create + update and update + update
  coalescing. Any other case (an entry in a batch, a queued delete or restore) gets a new entry, which is always
  correct. Sets (`add`/`remove`), deletes and restores come with the first entities that have them; Phase 3 reruns
  the writer against its `sync/*` vectors (risk R7).
- **Value checks** are table constraints (Drift warns on column checks written with the column's own getter).
- **Tests set the language** with `createTestContainer(language:)` / `pumpApp(language:)`; `testLocalOwnerId` is
  the owner ID they run as. The startup tests still write `ui.language`, which now covers the move end to end.
- No new dependencies and no new user-facing strings (nothing for the Urdu review).

### 2D plan (approved by the owner on 2026-12-18, with answers and additions)

Scope: PLAN §19 Phase 2 items 5, 6, 8 and 9, plus what 2C left ("2C plan", "Left to"). The full plan was presented
in plan mode; this is what it decided. Where it differs from the Phase 2 plan's 2D row, this plan wins.

**The PostHog project** (fact A; set up by the owner, 2026-12-18):
- eu.posthog.com, project "Kitaab dev", **Free plan**: one project, 1-year retention, usage capped, no card.
- "Discard client IP data" on; web autocapture, heatmaps, web vitals and session replay off.
- Nothing connected: no setup wizard, no GitHub, no data sources.
- The Free plan allows one project, so the staging and production projects (PLAN §14.1) are a **Phase 4 decision**
  (resume point, open item).

**What was checked before choosing** (2026-12-18):
- **`posthog_flutter`**: 6.5.1 (MIT) is the latest, and 6.x isn't marked experimental. But 6.0.0 was 24 days old,
  with 12 releases since.
  - **Default properties**: no option strips the default device properties. Only `beforeSend` can, and it doesn't
    run for events the native SDK starts itself.
  - **Android libraries**: `com.posthog:posthog-android` comes as a version range `[4.2.8,5.0.0)` (4.3.13 today), with
    `posthog` 7.4.9 (MIT), okhttp 4.12.1, okio 3.11.0, gson 2.10.1, curtains 1.2.5 and kotlin-stdlib 2.1.21 (Apache-2.0),
    and androidx lifecycle-process, lifecycle-common-java8 and core.
  - **Not used** (answer 1).
- **PostHog capture v1**: `POST https://eu.i.posthog.com/i/v1/analytics/events`.
  - Authentication: the public token as a Bearer token. Required headers: `PostHog-Sdk-Info`, `PostHog-Request-Id`,
    `PostHog-Attempt`, `PostHog-Request-Timestamp`.
  - Body: a `batch` of events with UUIDv7 `uuid`, `distinct_id` and `timestamp`; `options.process_person_profile:
    false`; gzip.
  - Answers: 200 with results per event; 408, 429 and 5xx retry.
  - Fallback: legacy `/batch/`.
- **AWSSDK.S3 4.1.4.3 → 4.1.100.1** (#23): AWS gives no reason for the number.
  - It follows AWSSDK.Core 4.1.100.0 (2026-12-15, endpoint providers generated from Smithy's `endpointBdd`; "all
    service packages updated to require new Core"). 4.1.100.1 needs Core ≥ 4.1.100.1.
  - Also in that range: retry on a monotonic clock, a SigV4 key-cache fix, and cached credentials kept after a
    refresh fails.
  - An `Amazon.S3.IO` fix too, but the backend doesn't use `Amazon.S3.IO` (grep).
  - Apache-2.0.

**2D delivers**:
1. **Analytics** (`lib/core/analytics`, our own client):
   - **Events**: a sealed `AnalyticsEvent` per PLAN §14.3 event, plus §14.2's common properties (`app_version`,
     `os_major`, `lang`, `is_guest`, `days_since_install` capped at 365).
   - **Before consent**: `capture()` is a no-op, with no queue and no Dio instance.
   - **The queue**: a device-only Drift table `analytics_events`, capped at 1,000 (the oldest dropped).
     - It flushes at 20 events, every 30 s in the foreground (the timer only with consent), and when the app goes
       to the background.
     - A batch holds at most 50 events, gzipped. 408, 429, 5xx and network errors keep the batch with backoff;
       400, 401, 413 and 415 drop it, with only the code logged. Per-event `drop` and `retry` results are followed.
   - **Privacy**: every event carries `process_person_profile: false` and `$geoip_disable: true`, with no
     `identify`/`alias`.
   - **Opt-out**: the install ID and the queue are deleted, the timer stops, and a flush in flight is dropped. Back
     on, a new UUIDv4.
   - **Never in crash reports**: the install ID never reaches Sentry (the scrubbing test is extended).
   - **Enforced by tests**: a test scans `lib/` for `capture(`, the transport and the host outside
     `lib/core/analytics` (PLAN §14.1's CI rule). A table test pins the allowed properties.
   - **The key**: `POSTHOG_PROJECT_KEY` in `config/*.json`. dev gets it at stop A; staging and prod stay empty
     until Phase 4. `AppConfig` accepts `phc_…` or empty.
   - **No real event from tests or CI**: tests get no key and a fake transport; the device tests answer "No,
     thanks". The only real event is the owner's at stop B.
2. **Local data: Drift schema 2**:
   - **Tables**: `user_settings` (PLAN §7's columns, `number_grouping` default `international`); `consent_records`
     (append-only, `policy_version` `draft-2026-12`); `sync_queue` (PLAN §8's columns; 2D writes `create`/`update`
     with §8.1's coalescing for those two); `analytics_events`.
   - **Migration 1 → 2** with make-migrations: `ui.language` moves into `user_settings`, and existing installs get
     `telemetry.install_date`.
   - **The local owner ID** (`guest.id`, a UUIDv4 at first launch) owns the rows: user settings are
     UUIDv5(ownerId, `user-settings`), consent records UUIDv7, **also after a sign-in** (answer 2).
     - **At sign-out** the rows stay: they're the install's. The app keeps its language, number format and
       consent, and becomes a guest.
     - **At account deletion** (here, or `auth_account_deactivated`) the cached profile and entitlements go as
       today; these rows stay.
     - **Phase 3** re-keys them at a guest upgrade and at a sign-in on a fresh install (PLAN §19 Phase 3 item 5).
   - **`moneyFormatOptionsProvider(currency)`**: grouping, symbol, and decimals from the map, or
     `defaultShowsDecimals`.
   - **New `kv_settings` keys**: `onboarding.completed_at`, `onboarding.currency` (Phase 3's first book),
     `telemetry.analytics`, `telemetry.install_id`, `telemetry.install_date`, `notices.dismissed`,
     `account.entitlements`.
3. **Onboarding** (`lib/features/onboarding`): steps 1 Language, 2 Currency, 3 Number format, 4 Account, 7 "Help
   improve the app" (PLAN §11.2 wireframe 1). There are no permission prompts.
   - **Skip**: steps 3 and 4 have Skip. **Step 7 has no Skip** (addition 2): "No, thanks" is the skip there, it
     writes a consent record with `granted: false`, `skipped_steps` never contains the consent step, and a test
     checks there's no Skip on step 7.
   - **Currencies**: PKR is preselected, with a searchable list from `currencies.json`. PKR, USD, EUR, GBP, AED,
     SAR, CNY and INR have Urdu names; the others show code, symbol and English name (answer 7).
   - **Number format**: international (1,234,567) preselected (answer 6; PLAN §7 and §11.2 unchanged).
   - **Step 4** opens 2C's chain, which returns to step 7. A sign-in there comes before consent, so its
     `sign_in_completed` isn't sent; `onboarding_completed.auth_method` carries it.
   - **Step 7's Yes** starts analytics and sends `onboarding_completed` (`starting_accounts: 0`, `budget_set:
     false` until Phases 3 and 5).
   - **The guard** (after forced update): until `onboarding.completed_at`, every route goes to `/onboarding`,
     except the forced-update screen, the sign-in chain, the email-link screens, "Account deleted" and
     `/restore-from-account`. A fresh database (after start fresh or "Set aside and sign in") runs onboarding
     again.
4. **Guest mode**:
   - **The indicator**: a persistent "Not backed up" indicator while signed out, whose Back up opens Create
     account / Sign in.
   - **Reminders move to Phase 4** (answer 3; PLAN §19 Phase 2 item 6 and Phase 4 item 12).
   - **The allow-list**: while signed out, only `GET /v1/config` and the auth calls the user starts reach the API,
     and a test proves a guest's whole run sends only `GET /v1/config`.
5. **Settings**: a Number format row, and the **"Help improve the app" switch** (addition 1).
   - **The switch** appends one consent record per change (`analytics`, `granted` true or false, `draft-2026-12`),
     with step 7's effects. On starts analytics with a new install ID; off deletes the install ID and the queue
     and stops the timer. A test covers both directions, and that each change adds exactly one record.
   - **`settings_changed`** for `language`, `number_grouping` and `crash_reporting`.
6. **Events in 2D**: `onboarding_completed`, `app_opened` (`cold_start`), `sign_up_completed` and
   `sign_in_completed` at 2C's success points (password, Google, Create account's automatic sign-in),
   `settings_changed`, and `forced_update_shown` (once per app session).
7. **Entitlements**: `GET /v1/entitlements` when signed in (at start after the config, and after each sign-in),
   cached as `account.entitlements` and removed at sign-out and deletion. Guests get the local free plan, never
   fetched.
8. **The overlays** (answer 5):
   - **Maintenance**: a non-blocking banner at the top of the shell and the sign-in screens. It shows the server's
     message or our default, while `maintenance.active` or after a `503 service_maintenance`, until the config
     says it's off.
   - **Notices**: Home banners per `id`. `info`, `warning` and unknown severities are dismissible (IDs in
     `notices.dismissed`, pruned when gone). **`critical` can't be dismissed**: it stays until the config no
     longer sends it. Plain text in a directional isolate.
9. **The "Transactions" label** (fact E): one line, never cut, at 360 dp in both languages.
   - First the theme's nav label style is tuned. If that isn't legible, `AppBottomNav` gets its own destination
     with a scale-down `FittedBox` (Material's `NavigationDestination` takes only a `String`).
   - It gets a golden at 360 dp, and it's its own commit.
10. **`tool/memory_check.ps1`** (answer 8): it keeps `adb install -r` (the app's data stays), so once onboarding is
    done on the phone the release build opens on Home.
    - **The check**: before it measures, the script reads the screen once with `uiautomator dump` (no taps), looking
      for the Home tab's semantics identifier `nav.home`.
    - **If it sees onboarding** (`onboarding.step`) or can't tell, it stops: "Onboarding is showing. Finish it once
      on the phone (choose 'No, thanks') and run the script again." Its parser test covers these cases.
    - **The memory scenario** marks onboarding done in its own setup.

**Pushes** (each after the local checks: format, analyze, generated code, `flutter test`, the coverage gate, the
goldens in Docker and the dry run, `--tags api` when the auth layer or entitlements change, the invisible-character
check after every `git add`, the script suites; no backend change is planned; the MCR digests at the start; CI read
with `gh`, reported, then the owner's review):
1. This plan and the records. Then `build/deps-2026-12b` from `main`, one commit per PR (#13 Mailpit v1.35.1, #14
   SeaweedFS 4.58, #23 Scalar 3.6.0 + MailKit 5.1.1 + AWSSDK.S3 4.1.100.1, #18 sqlite3 3.9.3), with the backend
   Docker checks, Trivy, the release APK checks and #18's Android classpath; the owner opens its PR (answer 9).
2. Local data: schema 2, the migration, the owner ID, the queue writer, the settings repository, the money-format
   provider.
3. Onboarding, the guard, guest mode, the Settings rows; the Transactions label (its own commit); the goldens.
   - **STOP A**: the owner gives the `phc_…` key, which goes into `config/dev.json`.
4. Analytics: the client, the events and their wiring, the scan and table tests, the scrubbing test.
5. Entitlements and the overlays; `integration_test/onboarding_flow_test.dart` (each step timed); the
   `memory_check.ps1` change.
   - **STOP B, the phone session** (`88594fbf`):
     1. **#18**: the 2C build (3.9.2, schema 1) gets a marker (Urdu, crash reports off). The deps build is installed
        over it with its data kept. Pass: it opens, `PRAGMA cipher` checks, the marker and the session are intact,
        and Set-aside data opens. **Afterwards the marker settings are put back** (language and crash reports as
        before), **and the report says so** (addition 3).
     2. **The 2D build over it**: Drift 1 → 2 on real data, and onboarding once. If the deps PR is merged by then,
        `main` is merged into 2D first.
     3. **Fresh installs**: guest and signed-in onboarding in en and ur (RTL), step timing, Skip and Back.
     4. **Consent "Yes" and the event in PostHog**, compared property by property against the list in the plan. The
        owner opens https://eu.posthog.com/events (the docs' "activity tab"), filters by `onboarding_completed`,
        then `app_opened`, expands the row and reads its raw JSON.
        - **Expected**: the five common properties, the event's own, `$geoip_disable: true`, and `distinct_id` = a
          random UUID.
        - **A finding**: `$ip`, `$geoip_…`, `$device_…`, `$os…`, `$screen_…`, `$locale`, `$timezone`, `$set`, a
          person with properties, or anything else not listed.
     5. **Opt-out**: the queue is empty and the ID is new afterwards. Then "No, thanks", and nothing reaches PostHog.
     6. **The guest allow-list**: seen in the API log.
     7. **The overlays** through `admin.remote_config`: maintenance, a 503, an info notice dismissed, a critical one
        that stays.
     8. **Push 7's unseen changes**: the Urdu "AM"/"PM", "Close" with TalkBack, F11's minutes.
     9. **The Transactions label** at 360 dp (`wm size`/`density` reset afterwards).
     10. **`memory_check.ps1`** after onboarding is done with "No, thanks". **If Home is over 110 MiB**: three sets
         of runs; the breakdown against stop C2 and `libapp.so`'s size; fix what Home loads but doesn't need; if
         it's still over, stop and ask (no budget or design change without the owner and an ADR; ADR-0026,
         ADR-0027).
   - Fixes after the owner's review, in 5b, 5c and so on.
6. Close-out docs, CLAUDE.md Commands, the resume point; the owner's review and merge.

**Risks**:
- **R1** capture v1 is newer than the legacy API. A contract test, the phone check, and `/batch/` as the fallback.
- **R2** whether "Discard client IP data" stops GeoIP; seen at step 4.
- **R3** scope: five pushes; the overlays could be split off.
- **R4** every app-building test meets the onboarding guard. Helpers set it done; a test proves the guard.
- **R5** memory, as above.
- **R6** machine-drafted Urdu: onboarding, consent, maintenance, the indicator, eight currency names.
- **R7** the queue's coalescing comes before Phase 3's `sync/*` vectors; Phase 3 reruns it.
- **R8** HyperOS may hide semantics identifiers from `uiautomator dump`. The script then stops with its message,
  and Claude reports before changing the check.

**Owner's answers** (2026-12-18):
1. Our own client on capture v1: ADR-0004 amended (dated, with the old text kept); the PLAN §4.3 row "Not used
   (2D)"; the scan test is §14.1's CI rule; legacy `/batch/` is the fallback.
2. The local owner ID owns the rows, also after a sign-in. PLAN §19 Phase 3 re-keys at a sign-in on a fresh
   install. The rows stay at sign-out and deletion.
3. Reminders to Phase 4; the indicator stays.
4. `draft-2026-12`.
5. A maintenance banner; dismissible notices except `critical`.
6. International stays the default.
7. The short Urdu currency list.
8. No `uiautomator` taps: `install -r` keeps the data; the script checks Home was reached or stops; the scenario
   marks onboarding done.
9. `build/deps-2026-12b` right after push 1 is approved.

**Additions** (2026-12-18, then approved): (1) the Settings switch's consent records and effects, tested both ways;
(2) no Skip on step 7; (3) the marker settings put back after #18's check, said in the report.

### 2C close-out (2026-12-16)

- **Delivered** (PLAN §19 Phase 2, the device side of items 1–3, 11, 13 and 14): email and password sign-in and
  sign-up, the five email links (opened or pasted), tokens, refresh and sessions on the device, the re-auth sheet,
  change and add password, change email, Google sign-in (continue, add, remove, confirm), sign-out, account deletion,
  Settings › Account, the database error screen's recovery, and the scrubbing tests. Backend: B1 (`inboxProven`), no
  "New sign-in" email for an account's first sign-in, and the device-name rule in the Domain. B2 (`azp`) wasn't
  needed. CI: the "App against the API" job.
- **Checked on the phone** at stop C and stop C2 (`88594fbf`, Android 13); F1–F9 and F11 fixed, F10 accepted.
- **Left to later, as planned** ("2C plan", "Left to"): onboarding, consent and the sign-in events (2D); app lock (2E);
  the website pages and obfuscation (2F); the resync, guest upgrade and the real app ID (Phase 3); App Links and the
  staging Google client (Phase 4); "Download my data first" (Phase 6).
- **Still open**: the items under "Unverified items"; the wrapped "Transactions" tab label; CI's licence gate and
  Gradle libraries (ADR-0030); the watch on Home's memory (resume point).
- **Exit code 139, explained** (the owner's question; nothing changed). When the database is down at start, Hangfire's
  registration of the recurring jobs fails after its retries (about 68 s), and the exception ends `Program` before the
  API listens. .NET prints the exception and aborts itself with SIGABRT, which is normally exit code 134. In the
  container the API is process 1, and Linux doesn't apply a signal's default action to process 1 from inside its own
  container, so SIGABRT does nothing; the C library then stops the process with an instruction programs may not run, which
  the kernel does enforce as SIGSEGV: 128 + 11 = 139. Seen on this PC (2026-12-16): the same image and the same refused
  database exit 134 with an init process as process 1 (`init: true`); a missing setting (the Data Protection
  certificate) does the same, 139 without and 134 with. The C library step is from how glibc's `abort()` works, not
  traced here. **It doesn't matter**: it's non-zero either way, so the host sees a failed start and restarts or keeps
  the old version, and the log has the whole exception first. It isn't a memory fault, nor out of memory (137).
  When reading a 139 from this API, look for "Unhandled exception" in the log.

### 2C resume notes, before the close-out (kept for reference)

- **Current state (2026-12-12): 2C (the app's sign-in) has started** on `phase-2-app-auth`, created from `main`
  at `2d5accb` (the merge commit of PR #11, 2B2; see "2B2 close-out" below). **Push 1 is the approved plan and
  the records** (docs only). The plan is under "2C plan" below; its progress table is "2C progress".
- **2B is done**: 2B1 merged as PR #10 (`a25e9c2`), 2B2 as PR #11 (`2d5accb`). Phase 2's backend identity work
  is finished; 2C–2F are app and website work, plus the small backend changes each plan lists (2C: B1).
- **Push 1 is on PR #12** (`71323bf`): CI #38 green (Changed areas `backend=false mobile=false`; Backend and Mobile
  skipped), security #56 green.
- **Stop A is done** (2026-12-13): the owner's setup after the Windows reinstall, the first build, and the new
  debug key's fingerprints are under "Development machine" → "After the Windows reinstall". The owner backs up
  the keystore outside the repo and makes the Google dev clients (needed at stop B). That record is a local
  commit that goes up with push 2.
- **Push 2 (the auth core) is pushed** (2026-12-13), with stop A's records: see row 2 of "2C progress";
  the owner reviewed it ("fine") with two fixes, done in push 3.
- **Push 3 (the email and password screens) is pushed** (2026-12-13): see row 3 of "2C progress"; the owner
  reviewed it ("fine").
- **Push 4 (B1, re-auth and the account actions) is pushed** (2026-12-14): see row 4 of "2C progress"; the
  owner reviewed it ("fine"), with one wording fix (`changeEmailSent`), done in push 5.
- **Stop B is done** (2026-12-14): the Google dev clients are in `infra/.env` (git-ignored) and
  `mobile/config/dev.json`. A real Google sign-in on the phone passed the server's `azp` check, so **B2 isn't
  needed** (see the log).
- **Push 5 (Google sign-in) is pushed** (2026-12-14): see row 5 of "2C progress". The Google Play services
  libraries it brings in are allowed by the owner under ADR-0030 (amending ADR-0014). The owner reviewed it
  ("fine") with three fixes, done before push 6.
- **Push 6 (the database error screen's recovery) is pushed** (2026-12-14), after the owner's three push 5 fixes
  in their own commits (see the log): see row 6 of "2C progress". The owner reviewed it with two fixes, done in
  push 6b.
- **Push 6b (the owner's push 6 review) is pushed** (2026-12-14): the key check runs on scratch copies, never
  on the real files, and the recovery texts no longer promise books from the account before sync. See row 6b
  of "2C progress". The owner reviewed it ("fine") with two changes, done in push 6c.
- **Push 6c (the owner's push 6b review) is pushed** (2026-12-14): the error screen's "Sign in to restore" now
  reads "Set aside and sign in", and the restore screen's icon no longer suggests a download. See row 6c of
  "2C progress". The owner reviewed it ("fine").
- **Stop C (the phone session) is done** (2026-12-15): results, findings F1–F10, N1 and Q1 under "2C stop C
  results". No app code was changed. The owner reviewed it with ten fixes, done in push 6d.
- **Push 6d (the owner's stop C review) is pushed** (2026-12-15): F1–F9 and Q1, each in its own commit; F10
  accepted, N1 already planned (PLAN §10.4). See row 6d of "2C progress".
- **Stop C2 (the short phone check) is done** (2026-12-16): results, F11 and the other changes for push 7 under
  "2C stop C2 results". No app code was changed. **Reviewed by the owner: fine** (2026-12-16).
- **Microsoft rebuilt the aspnet image** (seen 2026-12-16): `aspnet:10.0.16-noble-chiseled-extra` is now `d423e62c…`
  (was `ec3eec86…`; built 2026-12-15), with `libc6` 2.39-0ubuntu8.13, the version that fixes CVE-2026-136270 (read in the
  image's own package list). The SDK image is still `8e275ae1…`. **Pinned on
  `build/aspnet-rebuild`** (from `main` at `2d5accb`; commit `f6364f5`, `backend/Dockerfile` only; pushed 2026-12-16).
  Trivy 0.77.0 with CI's flags: nothing on the new image, the CVE on the old base. Integration 342, 0 failed, 0 skipped;
  compose and the migration bundle fine. **Merged by the
  owner as PR #21** (`7a697cf`, 2026-12-16; CI #58 and security #77 on `main` green) and into this branch in push 7.
- **For push 7** (the owner's answers, 2026-12-15 and 2026-12-16; **done**, row 7 of "2C progress"):
  1. The Urdu time shows "AM"/"PM", not intl's "a"/"p".
  2. The rate-limit test (`A_rate_limit_answers_429…`) must not depend on port 5432 or take nearly 60 s. Why the first
     request waits about 58 s for the database, and whether a real API that starts while its database is down makes
     every request wait like that, is explained to the owner before anything outside the tests changes.
  3. F11: a wait under a minute shows seconds; from a minute up, whole minutes, rounded up; in English and Urdu.
  4. The "Scrim" label becomes "Close" / "بند کریں", and every other sheet and dialog is checked. **An automatic check
     too**, because TalkBack on the re-auth sheet wasn't really heard: a widget test that every tappable item on Sign in
     and the re-auth sheet has a sensible label, in English and Urdu (Flutter's `labeledTapTargetGuideline`), and that no
     "Scrim" label is left.
  5. The scripts' commands are documented as `powershell -NoProfile -ExecutionPolicy Bypass -File …`.
  6. The delete question in Set-aside data doesn't mention a key when the entry has none (English and Urdu).
  7. "Google Play" in place of "پلے اسٹور" and "the Play Store" on the "something went wrong" data error.
  8. `main` is merged into this branch, once the owner has merged the image PR. Then the close-out docs.

### 2C progress (branch `phase-2-app-auth`)

| Push | Contents | Local checks | CI |
|---|---|---|---|
| 1 | The approved 2C plan (below); the 2B2 close-out records; the ADR-0016 amendment (the placeholder app ID through 2C, the real one before Phase 3's first Play upload); PLAN §10.2 (register, then sign in), §10.5 (the 409 row's misplaced parenthesis), §19 Phase 3 item 11 and Phase 6 item 9, §20; the development machine after the Windows reinstall. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | the invisible-character check, `ci_changes_test.sh` | PR #12 (`71323bf`): **CI #38 green** (Changed areas `backend=false mobile=false`; Backend and Mobile skipped; "CI result" passed) and **security #56 green** |
| 2 | **The auth core.** Backend: the device-name rule moves to `Kitaab.Domain/Identity/DeviceNames.cs` (`AuthEndpoints.IsValidDeviceName` calls it); a lone surrogate is now refused explicitly (before, `EnumerateRunes` turned it into U+FFFD and it passed). Contracts: `auth.device_name` (27 cases: the four cleaning steps in its description) and `auth.device_name_chars` (.NET 10's Cc, Cf, Zl and Zp ranges, checked by a C# test over every code point, so Dart's table can't drift; .NET 11 gives the same ranges); `auth.password_policy` now runs in Dart too (`password_common` skipped there: only the server has the list). App (`lib/core/auth`, `lib/core/api`): the device ID and the session in secure storage (the refresh token, never the access token; a damaged or unreadable entry is replaced, never fatal), `AuthSession` (single-flight refresh 60 s before expiry, one immediate retry with the same token after a lost answer for the grace, a generation check so an answer after sign-out is dropped; reuse, invalid or revoked → signed out, `auth_account_deactivated` → signed out as deleted), `AuthInterceptor` (Bearer, one retry after `auth_token_expired`/`auth_token_invalid`, never for a call with `X-Reauth-Token`), `AuthApi` (every 2C endpoint), `AuthService` (the device in each sign-in, one ASCII-only retry on `device_name_invalid`, best-effort logout with a 5 s limit), `ApiProblem` and the `error*` texts (29 keys, en and ur) for every 2C code; `X-Device-Id` on every request; the startup loads the session after the first frame. Crash scrubbing: an HTTP breadcrumb's URL keeps only scheme, host, port and path, with UUID and long-number segments replaced by `:id` (no query, fragment or userinfo). `config/dev.json` → `http://localhost:8080` and `GOOGLE_SERVER_CLIENT_ID` (empty in all three files, so the Google button stays hidden until stop B); `AppConfig` checks the ID's form. `tool/dev_phone.ps1` (adb reverse for 8080 and 8025, then `/health/ready` on the PC and through the phone). Tests: `test/api/auth_flow_api_test.dart` (tag `api`, 8 ordered tests against the real API and Mailpit), the scrubbing test (every flow, success and failure, through the real `scrubEvent`; no `LogInterceptor`). CI: `ci_changes.sh`'s `app_api` output (true when backend or mobile is), `ci.yml` calls `mobile.yml` with `checks` and `app_api` inputs, and `mobile.yml`'s new job **"App against the API"** (compose with the API, then `flutter test --tags api`). **Deviation from the plan's wording**: the `api` tag isn't excluded in `dart_test.yaml`, because package:test's `exclude_tags` wins over `--tags`; the tests skip themselves unless `KITAAB_API_URL` is set. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | backend: build (0 warnings), format, unit 667, architecture 10, the coverage gate (passed); the API image, then **integration 342 (none failed or skipped)** with `CI=true` and the image; compose up with the migrations and the API (all healthy, `minSupportedVersion` 0.1.0), the bundle again (no migration, 155 currencies), down. Mobile: format, analyze clean, generated code current, **628 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%, goldens dry run 168; **`flutter test --tags api` against compose: 8 passed** (the last test waits about 60 s for the sign-in limit, 10/min per IP, through `Retry-After`); `tool/dev_phone.ps1` on the phone `88594fbf`: the API answers 200 through the phone, and with compose down it exits 1. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container, because the Git for Windows installed after the reinstall has no `unzip`. The invisible-character check after `git add` | see the log |
| 3 | **The email and password screens.** App (`lib/features/account`, `lib/features/settings`): **Sign in**; **Create account** (one tap registers, then signs in automatically; a refused sign-in, whatever its reason, opens the same Check your email screen: the accepted leak in PLAN §10.2 "Register, then sign in" is the only difference between addresses); **Forgot password**; **Check your email** (the same text for every address, reason and answer, 429 included, and no link lifetime, because Create account can send a 24 h verify link, a finish-sign-up link, the "already registered" notice, a "Keep my account" link or nothing, and Forgot password a 1 h reset link, a "Keep my account" link or nothing (`Register.cs`, `PasswordReset.cs`): "If one arrives, open it and follow its steps. The email says how long its link works"; Send again asks the same endpoint again: resend after sign-up, forgot after Forgot password); **the verify banner** (Home and Settings › Account: the PLAN §10.2 risk in its text, Send the link again, Paste the link); **Paste the link**; **the five link screens** (verify and confirm run at once; reset and restore ask for a new password; revert asks first; `verify_requires_sign_in` offers Sign in, then tries again signed in, and Forgot password; `token_invalid` on reset offers Forgot password; reset and revert sign this device out when it was that account); **Settings** (minimal: one row, Account, reached from a new first row in More); **Settings › Account** (read-only until push 4: the address and whether it's confirmed, the sign-in methods, Sessions, Sign out with a confirmation; offline it shows the cached `/v1/me`, never another account's); **Sessions** (this device first and without a sign-out, sign out one other device or all of them, each confirmed); **`PATCH /v1/me {locale}`** on a language change while signed in (offline, kept and sent with the next refresh). Every form counts down a 429 from `Retry-After` and shows field codes under their fields. **Links** (owner's additions a and b): the router's first step moves a link into an in-memory holder (`PendingEmailLink`) and goes to the bare path, before any page is built; it takes the whole URL (what Flutter 3.50.1's Android embedding sends: `intent.getData().toString()`, since flutter/engine#41836) and the path-only form (`/reset-password#u=…&t=…`, what older embeddings sent), with the same checks, and refuses anything else; pasted text must be the whole URL; the link screen takes it once and drops it when it closes; deep linking is on (no `flutter_deeplinking_enabled` in the manifest, so the embedding's default, true); `MainActivity` drops the intent's data after Flutter reads it (`onStart`), and before Flutter can read it on a launch from Recents or a recreated activity; the dev flavor's intent filters (`src/dev/AndroidManifest.xml`: `http://localhost:8080`, the five paths); the paste field doesn't let the keyboard learn and reads the clipboard only on a tap; after a pasted link succeeds, the clipboard is emptied through the `kitaab/platform` channel (`clearPrimaryClip` on API 28+, an empty clip below). Design system: `PasswordField`, `NoticeBanner`, `ProgressButton` (in the gallery), and `AppTextField`'s new options. Theme: the app bar's back button is Lucide's arrow (`arrow_right` in RTL), like every other icon; the default Material arrow was the only Material icon on these screens. **Goldens**: 128 new images (13 screens and the 3 new components, 8 variants each), made in local Docker with `tool/update_goldens.ps1`; of the existing images only the 8 of More changed (its new first row, Settings); Home's and every other image came out byte-identical. **Push 2's two fixes**: the comment in `test/api/auth_flow_api_test.dart` (3 calls under the account-email limit each run, 5 an hour per IP and 3 per address; restart the api container before a second run within the hour), and `errorAuthLinkRequiresVerification` (en and ur) now says what the `google_link_reset` email does. The api test now reads Mailpit's links with the app's own parser. **Found and fixed while testing**: (1) a failing `device_info_plus` call made sign-in throw; the name now falls back to the platform's (`android`); (2) the reset and restore screens set state while closing; (3) the banner made Home overflow in Urdu at 200 % text: Home now scrolls (the existing Home images are unchanged); (4) with no cached profile, a start signed in didn't fetch the account, so Home showed no banner until Account was opened: it's fetched once at start; (5) the forced-update test "a 426 during use…" hung: `AuthSession`'s stream is synchronous, so the first session load (inside `tester.runAsync`, by the request interceptor) ran the new `AccountProfile` listener in the fake-async zone, whose database deletes then waited for fake-zone microtasks that `runAsync` never runs, and the config refresh's own database write queued behind them; a sign-out now clears the cache only when something is stored, so a start with nothing cached writes nothing. **The owner's finding before the push**: the router took only the whole URL, so a path-only location would have lost its token; fixed as above, with tests for both forms at a cold start and while running, in the router and the scrubbing test. **Deviations from the plan's wording**: the link and the check-email address live in in-memory holders (Riverpod, never saved); the intent is cleaned by `MainActivity` itself, with no call from Dart. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | mobile: format, analyze clean, generated code current (build_runner, gen-l10n), **739 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 296 made and compared in local Docker (`tool/update_goldens.ps1`, Linux), dry run 296; **`flutter test --tags api` against compose: 8 passed** (a fresh api container; the emailed links read with `EmailLink.fromUri`), then compose down; `flutter build apk --flavor dev --debug` (the Kotlin and the dev manifest compile; the merged manifest has the five-path filter and no `flutter_deeplinking_enabled`). No backend change, so no Docker checks for the backend. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container. The invisible-character check after `git add` | see the log |
| 4 | **B1, re-auth and the account actions.** **B1** (its own commit, `27e4b30`): `GET /v1/me`'s `providers[]` gains `inboxProven` (the link's `identity.user_logins.inbox_proven`; always false for `password`, and for `removedSignInMethods`, which only lists unproven links), an additive response field; unit tests, integration tests (own Gmail true; another address false, and that link is what the next password change removes; false after an email change), `openapi.json` and the mobile DTOs regenerated, PLAN §10.3 records it. App (`lib/features/account`): **`AccountActions`** (application layer): one re-auth, then the call once with the token held in one local variable: never stored, never sent again, whatever the answer (a lost answer, a 403 `auth_reauth_required`, a 401 `auth_token_expired`: the interceptor doesn't retry it either); every outcome is a step (done, the re-auth failed, the call failed, the session ended). **The re-auth sheet** (over the whole app): the password; a wrong one says only "That password isn't right." (no count of tries, en and ur, checked by a test); the fifth (`auth_session_revoked`) signs this device out through push 2's path and the sheet closes; `auth_reauth_required` keeps it open for one new re-auth with a new token; a 429 counts down; offline says so and sends nothing. An account without a password confirms with Google, which isn't in the app until push 5, so the sheet says Google sign-in isn't available (no such account can be signed in on a phone before push 5). **Change password / Add a password** (`POST /v1/me/password`): the rule checked before the re-auth; before, a warning for each Google sign-in that isn't inbox-proven (B1); after, what was removed (`removedSignInMethods`) and that every other device was signed out; field codes under the field; an unconfirmed address shows the verify banner instead of the form. **Change email** (`POST /v1/me/email`): the answer is 202 for every address (`EmailChange.cs`: a free address gets the confirm link, a taken one gets no link and its holder a notice, a reserved one nothing; the current address always gets a notice), so the text afterwards depends only on what was typed and promises no link: "Check {new} for an email from us, and follow its steps to confirm the change. Until it's confirmed, your email stays {old}. We also sent a notice about this request to {old}." **Delete account** (PLAN §11.2 wireframe 10, without "Download my data first" until Phase 6): what happens, then the re-auth and `DELETE /v1/me`; on 202 this device signs out as deleted (no logout call: the server already ended every session). **The deleted-account screen**: opened by the router whenever the session ends as deleted (deleted here; `auth_account_deactivated` from a refresh or any call), and by the sign-in screen when a sign-in is refused as deleted (the server says so only after the right password); its text is true in every case (removed for good 30 days after the deletion; the deletion email's link keeps it with a new password; Forgot password sends the link again). The deleted notice on Home gets "What now?". **Settings › Account** gains Change email, Change password (or Add a password), a notice for each unproven Google sign-in, and Delete account. Action screens show the signed-out notice in place when the session ends on them (`AccountGate`); they never navigate on their own. Design system: `ProgressButton(destructive:)` and `SettingsTile(destructive:)` (the theme's error colors), in the gallery. **The owner's Urdu fix**: "Google" in Latin letters in `errorVerifyRequiresSignIn`, and in the four other push 2 texts that also wrote گوگل (`errorAuthSocialTokenInvalid`, `errorAuthLinkRequiresSignIn`, `errorAuthProviderConflict`, `errorAuthProviderUnavailable`): push 3's report and log were wrong to say only one did; a test now checks that no Urdu text and no Urdu email writes گوگل. **Goldens**: 56 new images (7 screens × 8: the Google warning, the re-auth sheet, password done, change email and its answer, delete account, the deleted-account screen), made in local Docker; existing images changed: `progressbutton` and `settingstile` (8 each: the new destructive samples), `account_google_only` and `account_password_and_google` (8 each: the new rows), `account_unverified` (the 4 at 1x; at 2x the banner keeps the new rows below the fold), `link_verify_requires_sign_in` (the 4 RTL: Google in Latin letters). **The api test** now runs the password change and the deletion through `AccountActions`, waits out a 429 on the re-auth step, and checks `inboxProven` on the real `/v1/me`; still 3 calls under the account-email limit per run. **Deviation from the plan's wording**: "Offline: the button is disabled with a reason" became "the re-auth fails offline with the offline message and nothing is sent": the app has no connectivity package and the plan adds none. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | backend: build (0 warnings), format, unit 667, architecture 10, the coverage gate (passed); the API image, then **integration 343 (none failed or skipped)** with `CI=true` and the image; compose up with the migrations and the API (all healthy, `minSupportedVersion` 0.1.0), the bundle again (no migration, 155 currencies). Mobile: format, analyze clean, generated code current (build_runner, gen-l10n, swagger_parser), **776 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 352 made and compared in local Docker, dry run 352; **`flutter test --tags api` against compose: 8 passed** (a fresh api container), then compose down. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container. The invisible-character check after `git add` | see the log |
| 5 | **Google sign-in.** Stop B first (2026-12-14): the dev web and Android client IDs in `infra/.env` (git-ignored) and the web one in `config/dev.json` (`GOOGLE_SERVER_CLIENT_ID`; `config/README.md` and `app_config_test.dart` now expect it in dev, and staging and prod stay empty); a real sign-in on the phone passed the server's `azp` check, so **no B2**. **The dependency**: `google_sign_in` 7.2.0 (BSD-3-Clause) and its federated packages; on Android it brings Google libraries under the Android Software Development Kit License, allowed by the owner in **ADR-0030** (amending ADR-0014; the list is under "Dependencies added"). App: **`GoogleIdTokens`** (`lib/core/auth/google_id_tokens.dart`, the only file that uses the plugin): `initialize(serverClientId:)` once with the web client ID (retried after a failure); closing the chooser is no answer and shows nothing; the plugin's configuration, provider and UI-unavailable codes become the app-only code `google_unavailable` (the same text as the server's `auth_provider_unavailable`), anything else, a `PlatformException` or an empty token `google_failed`; only the code is kept (the plugin's exceptions and `GoogleSignInAuthentication.toString()` can carry the token or an address), and debug builds print the code name only; without a client ID the Google buttons are hidden. **Continue with Google** on Sign in and Create account (`POST /v1/auth/google` with the device and locale): every server code shows its own push 2 text (`auth_link_requires_sign_in`, `auth_link_requires_verification`, `auth_provider_conflict`, `auth_sign_in_conflict`, `auth_social_token_invalid`, `auth_provider_unavailable`), which says no more than the code does (no account enumeration); `auth_account_deactivated` opens the deleted-account screen. **Settings › Account › Google sign-in** (the Google row now opens it): **Add** (verified accounts only; choose the Google account first, then the password re-auth `link_google`, then `POST /v1/me/google`; `auth_provider_conflict` has its own text there, `errorGoogleLinkConflict`, because both of its cases are the user's own; an unconfirmed address shows the verify banner); **Remove** (re-auth with the password or Google, then `DELETE /v1/me/google`; every other device is signed out; an account with Google only is told to add a password first, with a button to Add a password); the unproven notice when Google's address isn't inbox-proven. **The re-auth sheet**: "Confirm with Google" for accounts with Google (not for `link_google`, which the server takes only with a password); a Google-only account now confirms with Google; another Google account says "That Google account isn't the one added to this account." (it doesn't count toward the five wrong passwords, as on the server). **Sign out** also signs out of the Google plugin (best effort). **Push 4's wording fix** (owner): `changeEmailSent` (en and ur) is conditional: "Check {newEmail}: if an email from us arrives, follow its steps to confirm the change. …". Design system: `ProgressButton(outlined:)` (in the gallery; asserts it isn't also destructive). Tests: the plugin wrapper with a fake plugin, the screens and every code, the re-auth sheet with Google, `AccountActions`' Google group, the scrubbing test with a Google re-auth, link and unlink, and a plugin failure carrying the address and the token. **Goldens**: 40 new images (Sign in with Google, Add Google, Google linked, Google only, the re-auth sheet with Google; 8 each), made in local Docker; existing images changed: `progressbutton` (8: the outlined sample), `change_email_done` (8: the new wording), `account_google_only` and `account_password_and_google` (6 each) and `account_unverified` (2: the LTR 1x) for the Google row's new chevron, where the row is on screen. **Deviations from the plan's wording**: "Use Google" is "Confirm with Google"; the plan's Add Google codes are all handled, with the shared texts except `auth_provider_conflict` (above). MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | mobile: format, analyze clean, generated code current (build_runner, gen-l10n, swagger_parser), **824 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 392 made and compared in local Docker, dry run 392; **`flutter test --tags api` against compose: 8 passed** (a fresh api container), then compose down; `assembleDevDebug` and the sign-in on the phone `88594fbf` (stop B). The Gradle dependency tree and every POM licence read (ADR-0030). No backend change, so no Docker checks for the backend. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container. The invisible-character check after `git add` | see the log |
| 6 | **The database error screen's recovery** (ADR-0002 amendment "Recovery on the device"). **The owner's push 5 fixes first, in their own commits** (`b6b95c2`, `c52ccc3`: see the log). Core (`lib/core/db`): `KeyStore` lists the stored `db.key.*` names (`readAll`, values dropped) and deletes one entry, the only deletion anywhere; **the key-record rebuild** (a damaged record and a stored entry that opens `kitaab.db`, by a read-write check, `SQLITE_CORRUPT` counting as a match, a check push 6b replaced with checks on copies: the damaged record is copied aside, then a new record names that entry and lists the set-aside files in the folder with the entry that opens each); **start fresh with a damaged record now copies it instead of moving it** (closing a kill gap: see the ADR); **restore** (checked first with nothing written, refused as `gone`, `noKey`, `keyUnreadable`, `keyDoesNotOpen` or `damaged`; then `pending` with `restoreFrom`, the current files aside as `replaced`, `restoring`, the file to `kitaab.db`; every open finishes it); **delete** (the files, then the key entry only if nothing else uses it, then the record; interrupted ones swept); the kill hook after every new step. App (`lib/features/app_start`, `lib/features/settings`): **the set-aside data screen** (date, reason, size; Restore and Delete, each confirmed; a file without a key can only be deleted), on the error screen while any file is set aside, and as Settings › Set-aside data while any is (`setAsideFilesProvider`); **"Sign in to restore"** on the error screen for every database reason except `diskFull` (start fresh's steps, then the app opens on a new screen, `/restore-from-account`: signed out it offers Sign in and Not now; signed in it says so; push 6b reworded its texts: books can't come back from the account until sync exists, and the data stays under Settings › Set-aside data); **the restart**: a restore from Settings shows a spinner app, disposes the running app's providers, closes its database, then runs the startup again on the restored data (or the error screen). **Found and fixed while testing**: the work after the first frame (the session load, the remote config, which writes to the database) kept running after a restart had replaced its app, and used the disposed container; it now stops, and drops errors the shutdown caused. 33 new texts (en and ur). **Goldens**: 40 new images (5 sets × 8: the error screen with set-aside data, the set-aside list, Settings with its row, the restore screen signed out and signed in), made in local Docker; existing images changed where "Sign in to restore" is on screen: `data_error`, `data_error_temporary`, `data_error_damaged` and `data_error_unexpected` (the 4 at 1x each, and `data_error_unexpected` at RTL 2x); `data_error_disk_full` and `app_start_error`, which don't offer it, are unchanged. **Deviations from the plan's wording**: "Sign in to restore" isn't offered for `diskFull` (setting the data aside frees nothing, as start fresh); it opens the restore screen rather than Sign in directly (so a user still signed in isn't asked to sign in, and Not now is possible); the rebuild's check opens read-write, not read-only (a read-only open refuses a file with a hot journal; replaced in push 6b). MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | mobile: format, analyze clean, generated code current (build_runner, gen-l10n), **880 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 432 made and compared in local Docker, dry run 432. The auth layer is unchanged, so no `--tags api` run; no backend change, so no Docker checks for the backend. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container. The invisible-character check after `git add` | see the log |
| 6b | **The owner's push 6 review: two fixes.** **1. The key check never touches the real files** (`4f4b893`; ADR-0002 amendment, "A damaged record is rebuilt"). The SQLite and SQLite3 Multiple Ciphers sources (2.7.1, the release the app builds with) show that a wrong key on a file with a hot journal ends in `SQLITE_CORRUPT` whenever the journal's first record isn't page 1, after cutting the file back to the journal's recorded size; push 6 counted `SQLITE_CORRUPT` as a match, so it could record a wrong key. Now every key is tried on copies in a scratch folder `db/key-check-…/` (the file alone, read-only, first; then the file and its journal, read-write, where only a clean open counts). The folder is deleted after the check, and the next open sweeps one a kill left. A copy that fails is reported like any other open failure (`diskFull:fs:28`). Restore's check uses the same copies. The kill hook fires after each copy (`keyCheckCopied`). **Tests** (`set_aside_data_test.dart`, "a hot journal"): a real hot journal is built and shown to be hot first (the file 200 KB+ past its committed size, the journal present, and the right key rolling it back on a copy); the wrong key on the real library gives `SQLITE_CORRUPT`, cuts the file to its committed size and leaves the journal; the rebuild with a damaged record and the wrong key listed first records the right key, rolls back and keeps the last committed data; a kill after every step leaves the real files as they were; a full disk at the copy fails open and start fresh with `diskFull` and changes nothing; a set-aside file with a hot journal is checked without changing it, then restored. With push 6's check put back, the main test fails (`fileDamaged:sqlite:11`). **2. The texts no longer promise books from the account** (`c4314cf`, goldens `e6e9690`): `restoreFromAccountSignedIn`, `restoreFromAccountBody` and `signInToRestoreBody` take the owner's wording; `restoreFromAccountTitle` ("Restore from your account") becomes "Your data is set aside"; the Urdu names the two screens by their Urdu titles (سیٹنگز، پھر الگ رکھا گیا ڈیٹا). A test checks, in both languages, that the three texts say books can't come back yet, that the two screen texts give the path, and that the title doesn't name the account. "Sign in to restore" (`databaseErrorSignInToRestore`) isn't renamed (owner). **MCR digests at the start**: aspnet unchanged (`ec3eec86…`); **the SDK image changed** (`aff8e563…` → `90e7fd8e…`), not pinned (the rule triggers on the aspnet digest; raised in the report) | mobile: format, analyze clean, generated code current (build_runner, gen-l10n), **886 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 432 made and compared in local Docker (only the 16 restore-screen images changed), dry run 432. No auth-layer or backend change, so no `--tags api` run and no backend Docker checks. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20, memory parser 5; `check_scripts_test.sh` 52 and `ci_tools_test.sh` 11 in an `ubuntu:24.04` container. The invisible-character check after `git add` | see the log |
| 6c | **The owner's push 6b review ("fine"): two changes** (`fb16900`, goldens `59a6e50`). **The button is renamed**: the database error screen's `databaseErrorSignInToRestore` reads **"Set aside and sign in"** / **"الگ رکھیں اور سائن اِن کریں"** (was "Sign in to restore" / "بحال کرنے کے لیے سائن اِن کریں"), the same words as its confirmation button `signInToRestoreConfirm`, since nothing comes back from the account before sync. The key name, the widget key (`databaseError.signInToRestore`), the route (`/restore-from-account`) and the class names stay. Updated where they describe the app as it is now: the arb descriptions, code comments, test names, ADR-0002's current sections and the stop C steps under "Unverified items"; past rows and log entries keep the old name. A test checks the label and the dialog's button in English, and that both languages use the confirmation's words. **The restore screen's icon** is `LucideIcons.archive` (was `cloud_download`, which suggested a download). **The owner's answers recorded**: the SDK digest stays unpinned (resume point); ADR-0002's normal-open note is accepted. **Goldens**: 38 images changed, all checked: the error screen wherever the button shows (`data_error`, `data_error_temporary`, `data_error_damaged`, `data_error_damaged_set_aside` at 1x, and `data_error_unexpected` at 1x and RTL 2x) and the 16 restore-screen images (the icon). At 2x the button is below the fold in the committed images, so a temporary test (not committed) scrolled to it: in Urdu at 2x the label wraps onto two lines, nothing clipped; in English at 2x it fits on one line. MCR digests at the start: aspnet unchanged (`ec3eec86…`), SDK still `90e7fd8e…` | mobile: format, analyze clean, generated code current (build_runner, gen-l10n), **887 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%; goldens: 432 made and compared in local Docker, dry run 432. No auth-layer or backend change, so no `--tags api` run and no backend Docker checks. Scripts: `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20 (no script changed, so the Ubuntu container suites weren't run again). The invisible-character check after `git add` | see the log |
| 6d | **The owner's stop C review: ten fixes, each in its own commit** (app only, except Q1). **F1** (`921ad70`): `/v1/config` is anonymous (no `Authorization`, never waits for a refresh); a 426 from any call is saved in `kv_settings` with this app version, so "Update required" shows from the first frame, offline too; only `/v1/config` answering that the version is supported (200, or 304 with the cached config) lifts it; a newer version ignores it; a 426 on a refresh doesn't end the session. **F4 and F5** (`2026650`): a sign-in (password or Google, also Create account's own) closes the whole chain (`sign_in_chain.dart`) and returns to the screen that opened it; the verify link's `verify_requires_sign_in` still returns to that link and tries it again, now after Create account too; when the session ends, the screens under Account close with what was typed in them (`AccountGate`, also while hidden behind another tab or a link); the deleted-account screen now opens over Account, not in its place. **F3** (`f6ae131`): every failed link has Continue (Home), with a text and a next step for each kind; a link refused as used or expired loses its form or button (Keep my old email, and the password forms), while an offline or 429 failure keeps it. **F6** (`cf7bc40`): Paste the link in Settings › Account. **F2** (`98443e5`): the selected tab's icon is `onPrimaryContainer`: dark `#CDEBE4` on `#0F4F45` 7.46:1 (was 1.38:1), light `#00201B` on `#CDEBE4` 13.58:1 (was 1.27:1, the same fault); unselected 7.50:1 and 7.16:1, unchanged. **F7** (`4379c23`): Language and Send crash reports are in Settings (`settings.language`, `settings.crashReports`). **F8** (`73448f2`): "حذف" and "تصدیق" in 22 texts; Urdu dates and times from intl's own formats ("منگل، 15 دسمبر 2:05 p": no comma after the month, the time with a Latin "p"/"a"; for the owner to decide), English unchanged; Sign out and Paste icons mirrored (`AppIcon`). **F9** (`a9d8196`): the reason `startFresh` reads "When it couldn't be opened". **Q1** (`cafee9e`): no "New sign-in" email for an account's first session ever, on any device, password or Google; the rule reads the account's sessions, which are deleted only with the account, so no migration; every answer and the contracts unchanged; PLAN §10.2 updated (SPEC doesn't say when the email is sent). Generated code brought up to date (`5a4ca24`). **F10** accepted and **N1** planned (PLAN §10.4): no change. **Goldens** (`176e83b`): 194 images changed and 8 are new (`link_verify_refused`). Changed: every screen with the tab bar (F2), the Urdu words, dates and mirrored icons (F8), Account (F6), Settings and More (F7), `link_verify_requires_sign_in` (its Continue, F3), the set-aside list (F9); all looked at by set. MCR digests unchanged at the start (`ec3eec86…`, `8e275ae1…`) | backend: build (0 warnings), format, unit 671, architecture 10, the coverage gate (passed); the API image, then **integration 343 (none failed or skipped)** with `CI=true` and the image; compose up with the migrations and the API (all healthy, `minSupportedVersion` 0.1.0), the bundle again (no migration, 155 currencies), down, then up again for stop C2. Mobile: format, analyze clean, generated code current (build_runner, gen-l10n), **950 passed, 12 skipped**, the coverage gate 99.7%; goldens: 440 made in local Docker, dry run 440; **`flutter test --tags api` against compose: 8 passed**. The invisible-character check after every `git add`. The phone wasn't used; `integration_test/` changes are analyzed only | see the log |
| 7 | **The owner's stop C2 review, and the close-out.** `main` merged in first (`8d1952e`, the aspnet rebuild, PR #21). **1** (`17bb138`): the Urdu time says "AM"/"PM"; English unchanged. **2** (`7c3c72e`, tests only): test hosts without a database get a fake job client, so `A_rate_limit_answers_429…` takes under 1 s (was about 56) and passes with or without PostgreSQL on port 5432; its two neighbours with the same wait are fast too. **3, F11** (`ae38431`, its test fixed in `f1f24b3`): a 429's wait shows seconds under a minute, then whole minutes rounded up. **4** (`d075f61`): a screen reader says "Close" / "بند کریں" for the area behind a sheet or dialog and for a sheet's handle (was "Scrim" and "Dismiss"), in every app the code starts (`app_material_localizations.dart`); `tap_labels_test.dart` checks every tappable item on Sign in and the re-auth sheet in both languages. **5** (`d4411c8`): the scripts' documented commands. **6** (`50aa34f`): the delete question names a key only when there is one. **7** (`5a6398d`): "Google Play" on the "something went wrong" data error. Goldens (`c59b532`): 16 images changed, all for the new texts (`sessions` and `set_aside_data` in Urdu, `data_error_unexpected` in both languages). Then these docs. Exit code 139 explained under "2C close-out" | Mobile: format, analyze clean, generated code current, **963 passed, 12 skipped** (8 `api` without the URL, 4 `password_common`), the coverage gate 99.7%, goldens made and compared in Docker. Backend: build and format clean, **671** unit, **10** architecture; Docker, with compose down first: the image, **integration 343, 0 failed, 0 skipped**; compose up with the migrations and the API; the bundle again; down. The 8 `--tags api` tests passed against compose. The script tests (52, 11, 22, 20 and 5 passed) and the invisible-character check | see the report; CI on the push |


### 2C stop C2 results (the short phone check, phone `88594fbf`)

Started 2026-12-15 on the dev debug build of `b960e0c`, installed over the old one with its data kept, with the API from
compose through `tool/dev_phone.ps1`. No app code changes during the session; failures (F11, F12, …) are fixed after the
owner's review, in push 7. MCR digests unchanged (`ec3eec86…`, `8e275ae1…`).

| Item | Result |
|---|---|
| F1, "Update required" online | **Verified** (2026-12-15): the minimum raised to 0.2.0 in `admin.remote_config`; `/v1/config` 426 (and the refresh 426); "Update required", no tab bar; the session wasn't lost (below) |
| F1, offline from the first frame | **Verified** (2026-12-15): Airplane mode on and the USB route for 8080 removed (no call in the API log); two cold starts showed "Update required", already there while the app's window was still fading in, never Home; with the minimum lowered on the server but not yet seen, a third offline start stayed blocked |
| F1, the block lifting | **Verified** (2026-12-15): back online with the minimum at 0.1.0, the start showed the saved block, `/v1/config` answered 304 and Home opened; the refresh was 200, so the 426s hadn't ended the session; the next start opened normally. The minimum, Airplane mode and the USB route are back as they were |
| F4, one sign-in after a pasted reset link (`test@example.com`) | **Verified** (2026-12-15): Account → Sign in → Forgot password → Check your email → I have the link → reset (204, the same password again) → Sign in; after one sign-in the app is on Account, with only Settings and More under it. The first try's link was refused (`reset` 400, "This link has expired or was already used. Use Forgot password to ask for a new one.", with Forgot password and Continue, which went Home); the likely cause is adb's typing, not the app: the second link was compared in the field before opening, was identical, and worked |
| F5, the session ends on Change password | **Verified** (2026-12-15): a made-up new password typed, then five wrong passwords in the re-auth sheet (401 each, only "That password isn't right."); the fifth closed the sheet and Change password, and Account said "Your session ended. Please sign in again."; `stopc.two@example.com` then signed in and landed on Account; Change password opened by hand was empty, and Back went to Account and Settings. No password changed |
| Q1, no "New sign-in" email for a first sign-in | **Verified** (2026-12-15): `c2.retry@example.com` made in the app (register 202, sign-in 200) got only the confirm email. Create account also returned straight to Account |
| The confirm link's retry after a sign-in (`verify_requires_sign_in`) | **Verified** (2026-12-15): a plain unconfirmed account never gets this answer (signed out, its link just confirms), only one with an unproven Google link, so a fake link was added to the throwaway account in the local test database. Signed out, the link said "Open this link in the app while signed in to that account…" (400) with Try again, Sign in, Forgot password and Continue; Sign in returned to the link, which confirmed by itself (204); Continue went Home |
| F3, used links at a cold start (one throwaway account's links, each used once from the PC; then the app closed and the link opened over adb) | **Verified** (2026-12-15), each answered 400 and kept the session. **Confirm** (signed in, confirmed): "…If your email address isn't confirmed yet, sign in and ask for a new link in Settings, then Account."; (signed in, not confirmed): "…Send the link again to ask for a new one.", its button sent a new link (202) and said so. **Confirm the new email**: "…If your email address hasn't changed, start again from Settings, then Account." **Keep my old email**: after the tap, "…so it can't bring your old address back…", and its button gone. **Reset** and **Keep your account**: their own texts, the password form gone, Forgot password offered. Continue on every one; it goes Home |
| API restart | 2026-12-15 18:18 UTC: the api container restarted once to clear the in-memory account-email limit (no setting changed) |
| F6, Paste the link in Settings › Account | **Verified** (2026-12-15): the row shows for a confirmed and an unconfirmed account; `c2.plain@example.com`'s confirm link entered there confirmed it (204). A first try was refused (400) because adb had dropped the link's last 27 characters (compared in the field); typed in small pieces it was identical and worked. This is very likely what happened in F4's first try too |
| F7, Language and Send crash reports in Settings | **Verified** (2026-12-15): both are in Settings and no longer in More (Settings and the dev gallery only); the switch turned off and on again; Urdu and back to English, each sent to the server (`PATCH /v1/me` 200) |
| Urdu: Continue with Google; Add a password, confirmed with Google; another Google account | **Verified** (2026-12-15): signed in to a Google-only account and landed on Account; the other Google account was refused in the sheet (401, "یہ وہ Google اکاؤنٹ نہیں جو اس اکاؤنٹ میں شامل ہے۔"), the right one confirmed it (200) and the password was added (200, "آپ کا پاس ورڈ شامل ہو گیا۔…") |
| Urdu: Remove Google, confirmed with Google | **Verified** (2026-12-15): re-auth 200, `DELETE /v1/me/google` 204, "Google سائن اِن ہٹا دیا گیا۔ باقی تمام آلات سائن آؤٹ ہو گئے۔" |
| Urdu: Add Google, the password-change warning and the removal text | **Verified** (2026-12-15) on the throwaway `c2.plain@example.com`: added (204, "Google سائن اِن شامل ہو گیا۔"), with the unproven notice on Google sign-in and Account; Change password showed the warning before, and after it (200) "… کے لیے Google سائن اِن ہٹا دیا گیا۔ آپ اسے سیٹنگز، پھر اکاؤنٹ میں دوبارہ شامل کر سکتے ہیں۔". The Google account was then put back on its own account, which keeps the test password added above |
| F8 in Urdu: words, icons, dates | **Verified** (2026-12-15, on screenshots): "حذف" and "تصدیق" on every screen seen; the Sign out icon mirrored; dates without the Latin comma ("منگل، 15 دسمبر 11:43 p"; the owner has chosen "AM"/"PM" for push 7) |
| Urdu: the refused restore | **Verified** (2026-12-15): the app's own test database was damaged (64 random bytes over its start, the app stopped); the error screen (in English: the saved language is in the damaged file); Set aside and sign in, then Continue; in Urdu the new entry has a key and offers بحال کریں; after its confirmation "یہ ڈیٹا اس فون پر بحال نہیں ہو سکتا۔" and no file changed. Only that entry was then deleted (its file, its line and its key); the two earlier entries are still there |
| F2, the selected tab's icon | **Verified by the owner** (2026-12-15): clear in dark mode and in light mode |
| TalkBack (English), the Sign in screen | **Verified by the owner** (2026-12-15): "all good" against the expected names: Back, Sign in, the Email and Password fields, Show password (Hide password after a double tap), Sign in, Forgot password, Continue with Google, Create account |
| API restart, the second | 2026-12-15 19:09 UTC: the api container restarted again to clear the account-email limit, for "Check your email" in Urdu (no setting changed) |
| F11, a long wait counts down in seconds | **Failed, F11** (2026-12-15, found while collecting the Urdu screens): after the account-email limit (429), Forgot password's button said "3588 سیکنڈ بعد دوبارہ کوشش کریں": almost an hour, in seconds, under a text that says to wait a little. Suggested for push 7: minutes for a long wait, seconds for a short one, in English and Urdu |
| The deletion screens in Urdu | Seen (2026-12-16): the throwaway `c2.plain@example.com` deleted from the phone to show them; the deleted-account screen, then Home's notice |
| TalkBack (English), the re-auth sheet | **Passed by the owner's decision** (2026-12-16: "its ok test pass and move on"). The owner reported hearing "Cancel"; what TalkBack said for the title, the text, Password, Show password and Confirm, and whether swiping stays inside the sheet, wasn't noted |
| The re-auth sheet's built-in labels (for the owner's review, with F11) | Seen 2026-12-16 in the phone's list of labels, in Urdu, not heard with TalkBack: the dark area behind the sheet is named "اسکریم" (Flutter's own "Scrim") and the sheet's handle "برخاست کریں" ("Dismiss"). "Scrim" means nothing to a user. Suggested for push 7: give the area behind the sheet our own label ("Close" / "بند کریں") |
| The owner's reading of the Urdu screens, sets 1 to 9 | **Read by the owner** (2026-12-16, "its good", "good"; no changes): Sign in, Create account, Forgot password, Check your email; Paste the link, Account with the confirm banner, the sign-out question, Settings; Account, Sessions, Change password; the "confirm it's you" sheet, Change email and its answer, Add Google (asked about "آپ کا ای میل" beside "اپنی ای میل": left as it is); Google sign-in added, the password-change warning and removal text, the link that needs a sign-in (from the goldens); the reset, keep my account and keep my old email links, a used confirm link; the other used links (asked about quotation marks around the button name "پاس ورڈ بھول گئے": left as it is); Set-aside data, its questions and the refused restore, the error screen for a damaged file. the other data error screens and "Your data is set aside" (from the goldens). **Two changes for push 7** (owner: "yes" to both): (1) the delete question leaves out "اسے کھولنے والی کلید سمیت" (and its English) when the entry has no key; (2) "پلے اسٹور" on the "something went wrong" data error becomes "Google Play", as on "Update required" |
| The owner's reading of the Urdu screens, set 10 (Delete account, Account deleted, Home's notice) | Shown to the owner (2026-12-16); no wording notes given |
| `tool/memory_check.ps1` (the scenario's new Language steps) | **Verified** (2026-12-16, 01:00): within the budget and the alarms. Home 104 MiB at 720x1600 (budget 110; 99 at stop C) and 121.4 at the phone's size, scenario peak PSS 196.5 (alarm 210), peak RSS 251 (alarm 265), Dart heap 25.2 (budget 40); the scenario test passed. A first run stopped before touching the phone (Claude gave `adb`'s path in the wrong form) |
| Put back at the end | The dev debug app of `b960e0c` installed again (its data is new: the memory check removed the app, with the two set-aside entries) and starts on Home; the screen size and density reset, Airplane mode off, the minimum version 0.1.0. The screenshots are deleted and the USB helper is stopped |

**Findings and changes for push 7** (reviewed by the owner on 2026-12-16; the answers are under the resume point, "For
push 7"; no code changed at stop C2)
- **F11. A long wait counts down in seconds.** After the account-email limit, the button says "3588 سیکنڈ بعد
  دوبارہ کوشش کریں". Suggested: minutes for a long wait, seconds for a short one, in English and Urdu.
- **The re-auth sheet's built-in label.** The area behind the sheet is named "Scrim" ("اسکریم") for screen
  readers. Suggested: our own label, "Close" ("بند کریں"), and a check of every other sheet and dialog.
- **The delete question in Set-aside data** (the owner said yes): no mention of the key when the entry has none, in
  both languages.
- **"Play Store" on the "something went wrong" data error** (the owner said yes): "Google Play", as on "Update
  required". The English text says "the Play Store" too, so both change.
- **The scripts' documented command.** This PC refuses plain `powershell -File tool/dev_phone.ps1` (and
  `memory_check.ps1`) because of its execution policy. Suggested: document `-ExecutionPolicy Bypass` in the command,
  which applies to that run only.
- **Watch**: Home's memory is 6 MiB under its budget on this phone (92.8 in Phase 1, 99 at stop C, 104 now). One
  run varies by a few MiB, so it isn't a failure, but the trend is up.
- Left as it is (the owner answered "good" when asked): "آپ کا ای میل" beside "اپنی ای میل", and no quotation marks
  around "پاس ورڈ بھول گئے" inside sentences.

### 2C stop C results (the phone session, phone `88594fbf`, Android 13, HyperOS/MIUI)

Started 2026-12-15 on the dev debug build of `d221d76`, with the API from compose through `tool/dev_phone.ps1`.
No app code is changed during the session; failures (F1, F2, …) are fixed after the owner's review.
MCR digests at the start: aspnet unchanged (`ec3eec86…`); the SDK image changed again (`90e7fd8e…` →
`8e275ae1…`), not pinned (owner's rule of 2026-12-14).

| Item | Result |
|---|---|
| `/v1/config` from the phone | **Verified** (2026-12-15): fetched on each start (200, then 304 with the cached ETag) |
| Forced update, online (English) | **Verified** (2026-12-15): `minSupportedVersion` raised to 0.2.0 in `admin.remote_config`; a start with the API reachable shows "Update required" with no bottom bar; lowered to 0.1.0 again, the next start opens Home. The row is back to its original value |
| Forced update, offline after it was seen online | **Failed, F1** (2026-12-15): the app opened on Home. See F1 |
| Forced update, Urdu | **Verified** (2026-12-15): with the app open and signed in, changing the language got `426` and "اپ ڈیٹ ضروری ہے" came up, right to left; **Update** opens Play ("Item not found", expected for `com.example`), Back leaves the app and never shows Home. After the block lifted, the app sent the refused language change again by itself (`PATCH /v1/me` 200) |
| Offline message | **Verified** (2026-12-15, by accident): the USB route dropped during Create account; the screen said "You're offline, or the server can't be reached…" and kept the typed text; the second try worked. `adb reverse` was lost twice, so a small watcher on the PC restores it during the session |
| Sign up (English) | **Verified** (2026-12-15): a made-up address; register 202, automatic sign-in 200, the verify banner, the confirm email in Mailpit |
| "Add links" for the dev links | **Not offered** (2026-12-15; risk R5 came true): MIUI's App info shows "Clear defaults" instead of "Open by default"; the system page opened directly shows "0 verified links" and no "Add links" (Android lists no `localhost` domain for the app). Links are opened with `adb shell am start` or pasted; Phase 4's real domain replaces these filters |
| Confirm-email link, cold start | **Verified** (2026-12-15): opened over adb with the app closed: refresh, then `POST /v1/auth/email/verify` 204; "Your email address is confirmed."; the banner is gone; rotating, Back and reopening from the icon don't bring it back (no second call in the API log) |
| A link, reopened from Recents after the process died | **Verified** (2026-12-15): Android sent the old `VIEW` intent again (seen in `dumpsys`); the app opened Home and made no verify call |
| A link while the app is open, and the icon after a link | **Verified** (2026-12-15): the same activity and engine answer in both orders |
| Forgot password, Mailpit, a pasted reset link (English) | **Verified except the sign-in after it, F4** (2026-12-15): forgot 202, the email in Mailpit; in Chrome the link opens a `localhost:8080` page that isn't there (expected, no "Add links"); copied and pasted into the app, reset 204, then "every device was signed out". Signing in afterwards looked as if it failed: see F4 |
| Re-auth with a wrong password (English) | **Verified** (2026-12-15): "That password isn't right.", no count; the sheet sits above the keyboard and the system bar; right password: re-auth 200 |
| Change password (English) | **Verified** (2026-12-15): re-auth, then 200 ("password changed" email in Mailpit); a second session made from the PC was ended (`password_changed`) and its next call got `401 auth_session_revoked`. A first try with another new password was refused (400) and could be corrected in place |
| Five wrong passwords in a row (English) | **Verified** (2026-12-15): the fifth ended the session on the server (`reauth_failed`, 5 failures); the phone said the session ended and asked to sign in again |
| Sessions (English) | **Verified** (2026-12-15): the list showed the phone ("This device") and the PC's session; signing the PC's out: 204, it left the list, and its next call got `401 auth_session_revoked`; the phone stayed signed in |
| Change email, the request (English) | **Verified** (2026-12-15): re-auth 200, then 202; the confirm email went to the new address and a notice to the old one; the account keeps the old address until it's confirmed |
| Confirm the new email by a pasted link (English) | **Verified** (2026-12-15): `POST /v1/me/email/confirm` 204; the app says so and Account shows the new address; signing out and in with it works. The paste screen was opened over adb (F6) |
| The clipboard after a pasted link worked | **Verified** (2026-12-15): the app's own Paste then says "There's nothing to paste", so Android's clipboard is empty. The owner was still offered a Paste; the likely source is Gboard, which keeps its own clipboard history (its log shows a clipboard suggestion at that time) and which an app can't clear. The link is single-use, so what's left there is useless |
| Keep your old email (revert), a pasted link (English) | **Verified on the server** (2026-12-15): the screen explains what it removes; `POST /v1/me/email/revert` 204, the reset email went to the old address, and the old password was refused afterwards (401). The "Your old address is back…" message and the signed-out Account screen were seen later, in Urdu |
| New password after the revert, the reset link (English) | **Verified** (2026-12-15): the link from the revert's email: reset 204, "password changed", sign-in 200, Account shows the old address again |
| A used link pasted again (English) | **Verified** (2026-12-15): the used revert link got 400 and "This link has expired or was already used. Ask for a new one."; the link stays on the clipboard (Paste brings it back). The screen still offers Keep my old email, which can't work (F3) |
| Add Google, when it's another account's sign-in (English) | **Verified** (2026-12-15): the chooser, then the password (re-auth 200), then `POST /v1/me/google` 409 and "This Google account can't be added: it's already used to sign in to another account…" |
| Continue with Google, an existing account (English) | **Verified** (2026-12-15): `POST /v1/auth/google` 200, signed in |
| Remove Google when it's the only way in (English) | **Verified** (2026-12-15): no Remove button; "Google is the only way to sign in to this account. To remove it, add a password first." with Add a password |
| Add a password to the Google-only account (English) | **Verified** (2026-12-15): Confirm with Google (re-auth 200), then 200 and "Your password was added"; Google stays, because it's confirmed through the account's email |
| Remove Google (English) | **Verified** (2026-12-15): confirmed with the password (re-auth 200), `DELETE /v1/me/google` 204, "Google sign-in was removed" |
| Continue with Google, when the Gmail address has an account with only a password (English) | **Verified** (2026-12-15): the server linked Google and signed in (200). This is PLAN §10.2's rule: Google is authoritative for a Gmail address, and the account was confirmed and its password too. `auth_link_requires_sign_in` needs another case: an address reserved by an email change, or an address Google isn't authoritative for |
| Add Google (English) | **Verified** (2026-12-15): to the made-up account (204, the link unproven, because the addresses differ) and back to the Gmail account (204, proven); the "Google sign-in was added" email came each time |
| Re-auth with Google, and with another Google account (English) | **Verified** (2026-12-15): the right account removed Google (`unlink_google`, method google); another Google account on the phone got 401 (`reauth_failed`, not counted as a wrong password) and the sheet says it isn't the one added |
| Change password with an unconfirmed Google link (English) | **Verified** (2026-12-15): Google with another address added to the made-up account shows the warning that a password change removes it; the change (200, `google_links_removed: 1`) removed it and Account says "Not added". The owner confirmed the messages; not checked on a screenshot |
| Change email to an address that has an account (English) | **Verified** (2026-12-15, by accident): the same 202 and "link sent" as any address; the server sent no confirm link (`address_taken`) |
| Continue with Google, a Google account new to the app (English) | **Verified** (2026-12-15): a new account, confirmed at once (Google is authoritative for Gmail) |
| `auth_link_requires_sign_in` (English) | **Verified** (2026-12-15): the Gmail account's email was changed from the PC, so its old address is reserved for the revert; Continue with Google with it got 409 and "To use Google with this email, sign in another way first…"; nobody was signed in |
| Airplane mode (English) | **Verified** (2026-12-15; the USB route to the API was cut as well, because Airplane mode doesn't stop it): a cold start stays signed in and shows the saved account; Sessions says it's offline, with Try again; back online, one refresh 200 and the list loads. The app killed while the server held its refresh: the next start refreshed and stayed signed in. The exact "answer lost after the server rotated" case wasn't reached on the phone (the `api` tests cover it) |
| Delete account, offline (English) | **Verified** (2026-12-15): the button isn't disabled; after the password it says "You're offline, or the server can't be reached…", nothing reached the server, and the account stayed |
| Delete account, with a second session (English) | **Verified** (2026-12-15): re-auth 200, `DELETE /v1/me` 202 (2 sessions ended); the phone shows Account deleted; the PC's session got `401 auth_account_deactivated`; signing in again shows Account deleted; Forgot password sent the "will be deleted" email again |
| Keep your account (English) | **Verified** (2026-12-15): the link from the email, opened over adb: a new password, 204, "Your account is kept" |
| Urdu, right to left: More, Settings, Account, Change email, Change password, Google, Sessions, Sign out, Delete account, the re-auth sheet | **Verified** (2026-12-15, on screenshots): mirrored, nothing clipped or overlapping, email addresses read left to right inside the Urdu text. Two small points in F8. The wording itself is the owner's to check |
| Urdu: change email, confirm, revert, new password | **Verified** (2026-12-15): a wrong password (401) and the right one; "link sent"; confirm 204; revert 204 with **"آپ کا پرانا ایڈریس واپس آ گیا…" and then the signed-out Account screen, the two not seen in English**; the reset link refused a common password (400, the reason under the field) and took a good one (204) |
| Urdu: sign in, Forgot password, Check your email, Paste the link, Create account, the confirm banner | **Verified** (2026-12-15): wrong password 401 with its message; forgot 202; a text that isn't a link is refused on the phone; a new account (register 202, sign-in 200) with the banner on Home and Account; the confirm link 204, and used again 400 (the F3 dead end, in Urdu too). The account's emails came in Urdu |
| Urdu: the account deleted on another device, Keep your account | **Verified** (2026-12-15): deleted from the PC's session; the phone, coming back to the app, got `401 auth_account_deactivated` on its refresh and showed Account deleted, then the notice on Home; the keep link with a new password 204; the next sign-in cleared the notice |
| The app's language, and the server's copy | **Verified** (2026-12-15): each change while signed in sent `PATCH /v1/me` 200; the app is back in English |
| Memory, `tool/memory_check.ps1` (PLAN §3.4) | **Passed** (2026-12-15, commit `227dc11`): Home 99 MiB (budget 110; 92.8 on 2026-12-05); scenario 200.2 MiB PSS (alarm 210; 194.8) and 246 MiB RSS (alarm 265; 242); Dart heap 24.5 MiB (budget 40; 22.9). All four grew a little; the scenario's PSS is 10 MiB under its alarm. The scenario doesn't open 2C's account screens. The check needs `adb` and `flutter` on PATH. It removes the dev app; the dev debug build was installed again |
| Recovery 1: a damaged data file (en, ur) | **Verified** (2026-12-15; the first 64 bytes overwritten through `run-as`): the error screen, no crash; "Still can't open it." after Try again; Start fresh appears after the second failed try (`keyMismatch`, by design); both confirmations fit in both languages, and Cancel changes nothing on disk |
| Recovery 2: Set aside and sign in (en, ur) | **Verified** (2026-12-15): the file renamed and kept with its key, a new file with a new key, `pending` null; "Your data is set aside" with Sign in, or with Continue when the account is already signed in; then Home |
| Recovery 3: restoring the damaged file | **Verified** (2026-12-15, English): refused ("This data can't be restored on this phone."); no file changed |
| Recovery 4: restoring a healthy file | **Verified** (2026-12-15): the app restarted on it; the language saved in it (Urdu) came back, the account stayed signed in, and the empty database was set aside as "replaced" |
| Recovery 5: deleting set-aside data (Urdu) | **Verified** (2026-12-15): the file, its line in `database-keys.json` and its key entry are gone (key names listed before and after), and Set-aside data left Settings |
| Recovery 6: a damaged `database-keys.json` | **Verified** (2026-12-15): the next start rebuilt it without asking, kept the damaged copy, and the data and the session were intact |
| Recovery 7: Start fresh (en), and both files damaged (ur) | **Verified** (2026-12-15): Start fresh sets aside, starts empty and keeps the session. With the data and the record both damaged, the screen says the file looks damaged and offers Start fresh at once; the list then shows both files as having no key, with Delete only |

**Failures and findings** (reviewed by the owner on 2026-12-15; fixed in push 6d, row 6d of "2C progress")
- **F1. The forced update isn't remembered offline.** After "Update required" was shown online, a start that
  can't reach the API opens the app normally. Two causes, both seen in the API log and the code:
  (a) the server answers `426` to `GET /v1/config` itself when `X-App-Version` is below the minimum
  (`AppVersionCheck` in `DeviceHeaders.cs` has no exemption for it), so the app can't read and save the new
  minimum; (b) signed in, the app doesn't send the call at all: `AuthInterceptor` refreshes the session first,
  the refresh gets `426`, and the config call is dropped (it isn't marked `authSkipExtra`). The saved config
  keeps the old minimum, and `markUnsupported()` lasts only until the app closes.
  **Fixed** (`921ad70`, app only): the config call is anonymous, and a 426 from any call is saved for this app
  version until `/v1/config` answers that the version is supported.
- **F2. The selected tab's icon is hard to see in dark mode**: `#00382F` on `#0F4F45`, about 1.4:1 (WCAG asks for
  3:1). Measured on a screenshot of Home. **Fixed** (`98443e5`): 7.46:1 in dark mode. Light mode had the same
  fault (1.27:1), now 13.58:1.
- **F3. An expired or used confirm link is a dead end.** "Confirm your email" shows "This link has expired or was
  already used. Ask for a new one." with no button: no way to ask, and none to Home (the app bar has no arrow at a
  cold start; only Back leaves). In the code the same holds for the confirm-new-email, revert and keep-account
  links; only the reset link offers Forgot password. **Fixed** (`f6ae131`): Continue on every failed link, and a
  text and a next step for each kind of link.
- **F4. After a password reset by a pasted link, Sign in seems not to work.** The first sign-in succeeds (200, and the
  session is live), but the app then shows "Check your email" and the first Sign in screen again, because both are
  still on the stack (Account → Sign in → Check your email → paste → new password → Sign in) and
  `leaveSignedIn` (`sign_in_screen.dart`) goes back one screen only. The owner signed in three times (08:34:55,
  08:35:17, 08:36:10 UTC; the server ended the first two as `replaced`) before Back showed the account signed in.
  Continue with Google from such a screen would do the same. **Fixed** (`2026650`): a sign-in closes its whole
  chain and returns to the screen that opened it.
- **F5. After the session ends on the Change password screen, the next sign-in comes back to it, with the typed new
  password still in the field**, even when another account signs in (seen 2026-12-15: the fifth wrong password, then
  a sign-in as a different test account). One tap on Save (and that account's password) would change the wrong
  account's password to it. Same navigation as F4: the sign-in goes back one screen instead of leaving the old
  account's screens. **Fixed** (`2026650`): the screens under Account close when the session ends, with what was
  typed in them.
- **F6. Signed in with a confirmed address, there is no "Paste the link".** Only the verify banner, Check your email
  and an incomplete link's screen have it, so the links that arrive while signed in (confirm the new address, undo
  the change) can't be used on a phone where "Add links" isn't offered. The 2C plan §2.1 puts it in Settings ›
  Account too. Found when testing the email change; for the test an incomplete link was opened over adb to reach it.
  **Fixed** (`cf7bc40`): a Paste the link row in Settings › Account, for every signed-in state.
- **F7. Language and Send crash reports are still on More.** The 2C plan (item 6 below) moves them to Settings;
  Settings has only Account. **Fixed** (`4379c23`).
- **F8. Urdu, for the owner's wording review.** (a) Two words for "delete": the account-deletion screens say
  "ڈیلیٹ" and the keep-account screen, the set-aside data and every email say "حذف", so one flow uses both.
  (b) Two words for "confirm": the app says "کنفرم" for an email address, the emails say "تصدیق". (c) Dates in
  Sessions and Set-aside data have a Latin comma after the month ("15 دسمبر,"), and the time keeps "PM". (d) The Sign out icon isn't mirrored.
  **Fixed** (`73448f2`), the owner's words: "حذف" for delete and "تصدیق" for confirm, everywhere. Dates and times
  are intl's own Urdu formats; the owner decides on the time's "p"/"a" after seeing it (row 6d). The Sign out and
  Paste icons are mirrored.
- **F9. The set-aside list says "When you started fresh" for "Set aside and sign in" too** (both write the reason
  `startFresh`). Small: the user chose a button with another name. **Fixed** (`a9d8196`): "When it couldn't be
  opened"; the recorded reason is unchanged.
- **F10. Delete account isn't disabled offline: accepted, not a finding** (owner, 2026-12-15). It's the deviation
  recorded in push 4 (row 4: no connectivity package), which the owner accepted then. The app asks for the password
  first and then says it's offline; nothing is sent or lost.
- **Not checked in stop C**: TalkBack; in Urdu, the Google flows past the "not added" screen (add, remove, Confirm
  with Google, the password-change warning) and the refused restore; a refresh whose answer is lost after the
  server has already changed the token (host tests and the `api` test cover it). The Urdu wording is for the owner
  to read; the dev app keeps two test entries in Set-aside data for that. All but the lost answer are in stop C2
  (the resume point).
- **Note N1. The account-email limit is shared per network**: register, resend, forgot and change email count
  together, 5 an hour per IP (PLAN §10.4, as designed). Testing hit it (`429`); the local API was restarted to
  clear its in-memory counters, no setting changed. People behind one mobile-network address (CGNAT, common in
  Pakistan) would share it too. **Already planned** (owner, 2026-12-15): PLAN §10.4 reviews the per-IP limits
  against real staging traffic in Phase 4. No change now.
- **Question Q1. A new password account gets a "New sign-in" email** at once, for the automatic sign-in after
  Create account (2026-12-15, Mailpit). PLAN §10.2 skips that email for a new Google account's first session;
  for a password account it says nothing. To decide: skip it there too? **Decided: yes** (owner, 2026-12-15), for
  an account's first sign-in ever; **done** (`cafee9e`).

### 2C plan (approved by the owner on 2026-12-12, with answers and additions)

Scope: PLAN §19 Phase 2 items 1–3, 11, 13 and 14 on the device. The full plan was presented in plan mode; this is
what it decided. Where it differs from the Phase 2 plan's 2C row, this plan wins.

**2C delivers**:
1. Email and password: sign up (then an automatic sign-in), sign in, the verify banner, resend, forgot password,
   the five email-link screens (verify, reset, confirm email, revert email, keep my account), change and add
   password, change email.
2. Google sign-in on Android with the dev client: sign in and sign up, link while signed in, unlink, Google
   re-auth, every 409 and the 503.
3. Tokens and sessions: secure storage, the device ID, single-flight refresh with the 60 s grace, reuse and
   revocation, the sessions list (revoke one or all), sign out.
4. Re-auth right before each sensitive action, the token sent once in `X-Reauth-Token` (ADR-0028).
5. Account deletion on the device: re-auth, `DELETE /v1/me`, local removal; other devices on
   `auth_account_deactivated`.
6. A minimal **Settings** screen with **Account** (the emails say "Settings, then Account" / "سیٹنگز، پھر اکاؤنٹ"),
   reached from More until 2D's onboarding; the language and crash-report switches move there.
   `PATCH /v1/me {locale}` when the language changes while signed in.
7. The database error screen's recovery (item 14): the key-record rebuild from the stored `db.key.*` entries,
   the set-aside manager (restore as current, or delete with its key entry), "Sign in to restore" (the resync is
   Phase 3).
8. The scrubbing guarantees: no token, password, email, Google ID token, reauth token, link token, link or device
   name in logs or Sentry, proven by a test.

**Left to**: **2D** onboarding steps 1–4 and 7 (step 4 opens 2C's screens), guest mode, consent, the PostHog
client and **`sign_up_completed` / `sign_in_completed`** wired into 2C's success points, entitlements cache,
overlays · **2E** app lock and Forgot PIN (reuses 2C's sign-in and re-auth) · **2F** obfuscation, Sentry symbols,
the website's five link pages (the `verify_requires_sign_in` text agreed here) and `assetlinks.json` ·
**Phase 3** sync before sign-out, the resync after "Sign in to restore", guest upgrade, removing books on
`auth_account_deactivated`, the real app ID · **Phase 4** App Links on the phone, the staging Google client ·
**Phase 6** "Download my data first" in the delete flow (PLAN §19 Phase 6 item 9).

**Items taken from "Later" and "Unverified items"**: the key-record rebuild; deleting a set-aside file with its
key entry; restore reachable from `unexpected`; **remote config and the forced update against a real API on the
phone**; start fresh on the phone; `azp` from Credential Manager; the memory budget re-measured on the phone.

**Flows** (every `code` maps to `error.<code>` in en and ur; an unknown code shows the generic message with the
correlation ID; 429 counts down from `Retry-After`; 426 shows the forced update):
- **Sign in** `POST /v1/auth/login`: 401 `auth_invalid_credentials` (nothing more), 401 `auth_account_deactivated`
  (the deleted-account screen), 409 `auth_sign_in_conflict`, 429. The link reads exactly **"Forgot password"** /
  **"پاس ورڈ بھول گئے"**, as the emails name it (a test pins it against both template files).
- **Create account** `POST /v1/auth/register` → 202, then an automatic sign-in; on 401 the "Check your email"
  screen, whose text never says whether the address had an account (PLAN §10.2, "Register, then sign in"). The
  password codes `password_too_short|too_long|common|breached|invalid`.
- **Verify banner** (Home and Settings › Account while unverified): until the address is confirmed, anyone with
  access to that inbox can reset the password and take the account (PLAN §10.2 accepted risk). Resend
  `POST /v1/auth/email/resend`.
- **Forgot password** `POST /v1/auth/password/forgot` → 202 (also resends "Keep my account" for a deleted account).
- **Re-auth sheet** `POST /v1/auth/reauth` (password, or Google where allowed; `link_google` password only): 401
  `auth_invalid_credentials`; the fifth → 401 `auth_session_revoked`, signed out on this device. The token lives
  in a local variable for one call, is sent once and never stored; a 403 `auth_reauth_required` means one new
  re-auth.
- **Change or add password** `POST /v1/me/password`: **before**, when a Google link isn't inbox-proven (B1), a
  warning that the change removes Google sign-in for `<displayName>`, which can be added again; **after**,
  `removedSignInMethods` is shown with an Add Google button, and "other devices were signed out".
- **Change email** `POST /v1/me/email` → 202. After the confirm, every link is unproven (PLAN §10.2), so the next
  password change shows the same warning; Settings › Account says so until then.
- **Add Google** (verified): pick the Google account, re-auth `link_google`, `POST /v1/me/google`: 409
  `auth_provider_conflict`, `auth_link_requires_verification`; 401 `auth_social_token_invalid`. **Remove Google**:
  re-auth `unlink_google`, `DELETE /v1/me/google`: 409 `auth_last_sign_in_method` ("add a password first").
- **Continue with Google** `POST /v1/auth/google`: **409 `auth_link_requires_sign_in`** → "To use Google with this
  email, sign in another way first, then add Google in Settings › Account. If you can't sign in, use Forgot
  password" (nothing about the account's state); 409 `auth_link_requires_verification`, `auth_provider_conflict`,
  `auth_sign_in_conflict`; 401 `auth_account_deactivated`, `auth_social_token_invalid`; 503
  `auth_provider_unavailable`. Cancel shows nothing.
- **Sessions** `GET /v1/sessions`, `DELETE /v1/sessions/{id}`, `DELETE /v1/sessions`; device names in a
  directional isolate. **Sign out** `POST /v1/auth/logout`, best effort offline.
- **Delete account** (wireframe 10 without the export button): re-auth `delete_account`, `DELETE /v1/me` → 202,
  local removal, "removed for good in 30 days; to keep it, use 'Keep my account' in the email".
- **Any 401 `auth_account_deactivated`** (refresh, any request, login, Google): local removal first, then "This
  account was deleted. If that wasn't you, open 'Keep my account' in the email, or use Forgot password to get a
  new link".

**Email links before App Links** (`{LinkBaseUrl}/<page>#u=<userId>&t=<token>`; compose's base is
`http://localhost:8080`): dev-flavor intent filters for `http://localhost:8080` and the five paths (unverified:
turned on once in App info → Open by default; Phase 4 replaces them), **"Paste the link"** (the path that stays),
and `adb shell am start` for testing. Per page: **verify** refreshes first when the access token expires within
60 s, then sends `Authorization` (clears `password_unconfirmed`); **`verify_requires_sign_in`** → "Open this link
in the app while signed in to that account. Or use Forgot password: it confirms the address but removes the
Google sign-in that wasn't confirmed; you can add Google again in Settings › Account" (the owner's words, review
of 2b item 2; the website uses the same); **reset** and **restore** take a new password; **confirm** sends
`Authorization` when `u` is the signed-in user; **revert** and **reset** sign this device out when `u` matches.

**Link tokens are secrets** (owner's addition a): the router's top-level redirect moves `u` and `t` into an
in-memory holder and replaces the location with the path only, before any page is built, so no stack,
`GoRouterState`, history or restoration data holds the fragment; no `Restorable*` holds a token. A small Kotlin
method clears the launching intent's data after Flutter reads it, and a launch from Recents is ignored. The paste
field turns off suggestions, autocorrect, the keyboard's learning and autofill. **The clipboard is cleared**
(owner's addition b) after a pasted link succeeds: `clearPrimaryClip()` on API 28+, empty text on 24–27; a
failed link leaves it.

**Input rules**: the password field counts code points after NFKC (10–128, live), trims nothing, sends the raw
text; Dart runs the `auth.password_policy` vectors except `password_common`. The device name strips Cc, Cf
(ZWJ, ZWNJ included), Zl, Zp and lone surrogates, collapses whitespace, trims, cuts to 100 UTF-16 units at a
grapheme boundary, falls back to the model, and retries once with the ASCII model on `device_name_invalid`. A
new shared suite `auth.device_name` (Dart strips; C# checks each result passes `IsValidDeviceName`), with the
Dart Cf table checked against .NET's.

**Tokens on the device**: `flutter_secure_storage` with the database key's options. `auth.device_id` (a random
UUID per install) lives there, not in the database, because the refresh token is bound to it. `auth.session`
holds the refresh token and expiries; **the access token stays in memory**. `/v1/me` is cached in `kv_settings`.
One refresh at a time (a single in-flight `Future`), 60 s before expiry and after a 401 `auth_token_expired`
or `auth_token_invalid` (one retry); **the new pair is saved before it's used**, and the old token is kept until
then, so a lost response is retried within the 60 s grace. Reuse, `auth_refresh_invalid`, `auth_session_revoked`
or the 365-day end sign the device out (local data kept); `auth_account_deactivated` also removes the account's
data. Network errors, 5xx and 429 keep the tokens. No Dio logging in any build; the auth layer throws only
`ErrorWithCode` types.

**The phone and the API**: compose on the PC with `--profile api`; `adb reverse tcp:8080 tcp:8080` (and 8025 for
Mailpit) through a new `tool/dev_phone.ps1`; `config/dev.json`'s `API_BASE_URL` becomes `http://localhost:8080`
(no emulators); a new key `GOOGLE_SERVER_CLIENT_ID` (the web client ID; empty hides the Google button).

**Google OAuth clients** (owner; neither ID is a secret): a Google Cloud project; Google Auth Platform →
Branding, Audience External in Testing with the phone's Google account as a test user, default scopes; a **Web
application** client (no origins or redirects; its secret unused) and an **Android** client for
`com.example.kitaab.dev` with the new debug SHA-1. The IDs go into `infra/.env` (`GOOGLE_WEB_CLIENT_ID`,
`GOOGLE_ANDROID_CLIENT_ID`) and `mobile/config/dev.json` (`GOOGLE_SERVER_CLIENT_ID`).

**Backend changes**: **B1** `GET /v1/me`'s `providers[]` gains `inboxProven` (additive), in its own commit with
tests, `openapi.json` and the mobile DTOs. **B2** only if the phone shows Credential Manager's `azp` differs:
that rule alone changes. Nothing else.

**Dependencies**: `google_sign_in` 7.2.0 (BSD-3-Clause, flutter.dev; Android through Credential Manager,
`google_sign_in_android` 7.2.20). Its ID-token API, exception codes and minSdk are read in the source before use
(ADR-0014 review in push 5). `characters` only if Flutter's re-export isn't usable. No deep-link package: Flutter's
built-in deep linking feeds go_router.

**Tests**: unit (token store, single flight, grace retry, every outcome, re-auth once, error mapping, link
parsing, the vectors, the recovery steps with the kill hook); widget (every screen and outcome, RTL); goldens
(the new screens in en and ur × light and dark × text scale 1.0 and 2.0); **`api`-tagged tests against compose**
with Mailpit (register → verify → second device → rotation and grace → reuse → sessions → re-auth ×5 → password
change → email change → delete → the other session's `auth_account_deactivated`); a **scrubbing test** (needles:
password, access, refresh and reauth tokens, Google ID token, email, device name, user ID, **the link token and
the full link** opened as a deep link and as a pasted link) over logs, Sentry events and breadcrumbs, the route
stack and restoration data; the clipboard rule. **CI**: a new `mobile.yml` job "App against the API" (the API
image, compose with `--profile api`, `flutter test --tags api`), selected by a new `app_api` output of
`ci_changes.sh` (true for `mobile/`, `backend/`, `contracts/`, `infra/` or the workflows), required by "CI result"
when selected and skipped otherwise, with `ci_changes_test.sh` cases for each area.

**Pushes** (each after the local checks: format, analyze, generated code, `flutter test` and `--tags api` when the
auth layer changed, the coverage gate, the golden dry run, the invisible-character check after every `git add`,
both script suites; backend changes add the .NET checks and the Docker checks in order; the MCR digest read at
the start; CI read with `gh`, reported, then the owner's review):
1. This plan and the records.
   - **STOP A**: the owner's setup; Claude builds once, sends the debug SHA-1 and records it below (owner's
     addition d); the owner makes the Google clients.
2. The auth core, the vectors, the scrubbing test, `dev.json`, `tool/dev_phone.ps1`, the `api` tag and the CI job.
3. The email and password screens, the five link screens (with the token rules and the clipboard), minimal
   Settings › Account, Sessions, Sign out, the locale `PATCH`.
4. B1 in its own commit, then re-auth, password and email changes, deletion, `auth_account_deactivated`.
   - **STOP B**: the Google client IDs.
5. Google: sign in and up, link, unlink, Google re-auth.
6. The database error recovery.
   - **STOP C**: the phone session with the owner (the email flow through Mailpit; intent filters, paste, back,
     rotate and Recents; the clipboard; Google with `azp`; `auth_link_requires_sign_in`; password and email
     changes; delete with a second session; Airplane-mode refresh; Urdu RTL; the forced update against the real
     API; start fresh, the set-aside manager, "Sign in to restore"; `tool/memory_check.ps1`). Fixes in 6b, 6c…
7. Close-out docs, CLAUDE.md Commands, the resume point; the owner's review and merge.

**Risks**: R1 the image scan stays red until Microsoft's rebuild (backend pushes); R2 `azp`/`aud` unproven until the
phone; R3 Google's "canceled" also hides misconfiguration; R4 a process killed between a refresh response and its
write, then more than 60 s → signed out (Phase 3's background isolate must share the single flight: under
"Later"); R5 HyperOS may not offer "Add links" for `localhost` (paste and `adb` remain); R6 Unicode drift (the
vector and the one retry); R7 scope; R8 the new CI job's time; R9 Flutter reading the intent before it's cleared
(checked on the phone; in-memory fallback; single use on the server); R10 losing the debug keystore again.

**Owner's answers** (2026-12-12): 1. B1 yes, its own commit. 2. All five link screens in the app. 3. The "App
against the API" job, in "CI result" and the area detection. 4. Automatic sign-in after sign-up. 5. The minimal
Settings screen. 6. Delete without "Download my data first" until Phase 6, with the PLAN note. 7. The two events
in 2D. **Additions**: a. link tokens are secrets (route, intent, restoration, scrubbing test); b. the clipboard
cleared after a pasted link succeeds; c. PLAN §10.2's register-then-sign-in note (done in push 1); d. the debug
SHA-1 in PROGRESS, the keystore copied outside the repo.

### 2B2 close-out (2026-12-12)

- **PR #11 was merged into `main` by the owner as `2d5accb`** (a merge commit). The owner bypassed the required
  "CI result" once, because its only failure was the image scan (CVE-2026-136270 in `libc6`; see "CI #30 on push
  2c"), and removed the bypass right after. The branch `phase-2-backend-deletion` is deleted on GitHub.
- **CI #36** on the PR (`423ff30`, push 6): failed only in "Scan the image" (`libc6` 2.39-0ubuntu8.12, fixed in
  8.13); unit 613, architecture 10, integration 342, none failed or skipped; compose and the bundle check green;
  the OpenAPI check and the three mobile jobs green. **Security #54 green.**
- **CI #37** on `main` (`2d5accb`): the same: failed only in "Scan the image"; unit 613, architecture 10,
  integration 342, none failed or skipped; everything else green. **Security #55 green.**
- `main`'s CI stays red in the scan until Microsoft rebuilds `aspnet:10.0.16-noble-chiseled-extra`; the standing
  digest check continues (2026-12-12, start of 2C: unchanged, `ec3eec86…` and `aff8e563…`).

### 2B2 progress (branch `phase-2-backend-deletion`)

| Push | Contents | Local checks | CI |
|---|---|---|---|
| 1 | The approved 2B2 plan (below); push 5d's CI, the merge of PR #10 and `main`'s CI recorded; the 5d row's wording corrected to name the JSON escape for an apostrophe | the invisible-character check and its tests, `ci_changes_test.sh` | docs only (no PR yet, so no CI ran) |
| 2 | First commit: the owner's two corrections to the plan (register's own budget, since put back in 2b; per-account scan needles). Then: migration `AccountPurge` (only indexes: `ix_users_purge_after` on (purge_after, id), `ix_refresh_tokens_expires_at`, `ix_outbox_processed`, `ix_audit_occurred_at`, `ix_audit_target`, and the expression indexes `ix_audit_details_user_id` and `ix_outbox_user` in its SQL); `DELETE /v1/me`; `POST /v1/auth/account/restore` (the `RestoreAccount` link kind and its own token path); the revert on a deactivated account cancelling the deletion; the dispatcher's per-type recipient rule; item 7 (register and forgot resend the deletion email; push 2 also gave register a separate budget, removed in 2b); the emails `account_deletion_scheduled` (an optional device paragraph), `account_restored`, `account_deletion_cancelled` (en/ur); the `AuditEvent` rule for `user_id`; the matrix rows for both endpoints (DELETE /v1/me in the full matrix already); mobile DTOs regenerated | backend: build, format, 948 tests (834 passed, 114 skipped: Docker), the coverage gate; mobile: format, analyze, 493 tests; the invisible-character check and both script suites | no CI: no PR was open yet |
| 2b | The reviewer's correction: register's limit goes back to `main`'s rule exactly (the shared `IEmailRateLimiter`, after the password policy and HIBP, before the hash and the lookup, once per request); `IRegisterEmailBudget`, `RegisterEmailBudget`, the `RegisterEmailsPerAddressPerHour` option, its DI line and test-host setting, `FakeRegisterBudget` and the `sendEmail` flag removed; register's emails queued on every path again; item 7 kept; `main`'s versions of `The_per_address_limit_applies_to_new_and_existing_addresses_alike` and `One_email_normalization_…` restored; the two register-budget integration tests deleted; new unit tests for the uniform limit | backend: build, format, 941 tests (833 passed, 108 skipped: Docker), the coverage gate; the invisible-character check and both script suites; `openapi.json` unchanged | PR #11 (`79a82dc`, covering pushes 2 and 2b): **security #47 green; CI #29 failed** only in "Scan the image" (see below); every test passed: unit 599, architecture 10, integration 332, none skipped; the five mobile jobs and the OpenAPI check green. The failed scan skipped "docker compose up, with the migrations and the API" |
| 2c | The owner's decision A: the base images move to .NET 10.0.16 (`build(deps)`, `2907efa`): `aspnet:10.0.16-noble-chiseled-extra@sha256:ec3eec864c197dc642d95cb0c5439cf4c8b8b2d12a1de3d93438580f3dace63e` and `sdk:10.0.405-noble@sha256:aff8e56307cc2389d1b07d60a2d9512402361d445be6e24630e1edf89ae50bcd` (multi-arch index digests, read from MCR and checked against the manifest bodies right before the commit); PLAN §4's table and the dependency list updated | Docker isn't available here, so CI is the check; the invisible-character check | PR #11 (`539f506`): **security #48 green; CI #30 failed** only in "Scan the image": the same `libc6` 2.39-0ubuntu8.12 in the 10.0.16 image (the log confirms the scanned image was built from `aspnet:10.0.16-…@sha256:ec3eec86…` and `sdk:10.0.405-…@sha256:aff8e563…`, runtime 10.0.16); every test passed: unit 599, architecture 10, integration 332, none skipped; the five mobile jobs and the OpenAPI check green. "docker compose up, with the migrations and the API" and "The migration bundle is safe to run again" were skipped again |
| 2d | The owner's decision: wait for Microsoft's rebuild, and reorder the scan. In `backend.yml`, "Install Trivy 0.77.0" and "Scan the image (high and critical, with a fix available)" move, unchanged (same version, checksum, command, flags and severities, no `if:`), to after "The migration bundle is safe to run again" and before "Compose logs", with a comment: a finding no longer skips the compose acceptance, and it still fails the job. At the start of 2d the MCR digests were unchanged (`aspnet:10.0.16-noble-chiseled-extra` still `ec3eec86…`, `sdk:10.0.405-noble` still `aff8e563…`), so no `build(deps)` commit | the invisible-character check and both script suites | PR #11 (`806e3de`): **security #49 green; CI #31 failed only in "Scan the image"** (the known `libc6`); unit 599, architecture 10, integration 332, none skipped; **"docker compose up, with the migrations and the API" and "The migration bundle is safe to run again" both green** (the bundle applied `InitialCreate`, `IdentityAndOutbox`, `AccountAndEntitlements` and `AccountPurge`; the second run applied nothing; 155 currencies); the five mobile jobs and the OpenAPI check green |
| 3 | The purge and retention: `PurgeAccountsHandler` (batches of 50 in (purge_after, id) order after the last seen, one transaction per account under `FOR UPDATE SKIP LOCKED`, a failing account skipped and retried next run), `IAccountPurgeStore` (the lookups inside JSON use exactly `details ->> 'user_id' = @id` and `payload ->> 'userId' = @id`), `IAccountPurgeStep` (Contracts) for later phases, `RunRetentionHandler`; the jobs `account-purge` (03:30 UTC) and `retention` (04:00 UTC), with no arguments; the metric `kitaab.account_purge.failed`; unit tests on the fakes; integration tests: the leftover scan through the real flows and Hangfire (before: every needle found; after: none, nor in the purge's logs and traces), a failing account, a held row, the `EXPLAIN` of the purge's statements, retention's cutoffs. At the start of push 3 the MCR digests were unchanged (`ec3eec86…`, `aff8e563…`) | backend: build, format, 954 tests (841 passed, 113 skipped: Docker), the coverage gate (607 unit); the invisible-character check and both script suites; `openapi.json` unchanged | PR #11 (`44a4600`): **security #50 green; CI #32 failed** in "Integration tests": 3 of 337 failed (unit 607 and architecture 10 passed), both causes mine (see below); so compose, the bundle check and the scan were skipped. The `EXPLAIN` test and the retention test passed. Fixed in push 3b |
| 3b | CI #32's two fixes: `ListDueAsync` selects `id, purge_after` (EF maps the row type's properties to snake_case column names); the scan test's wait for the Hangfire job casts `invocationdata::text` (Hangfire.PostgreSql stores it as jsonb). MCR digests unchanged at the start | backend: build, format, 954 tests (841 passed, 113 skipped: Docker); the invisible-character check and both script suites | PR #11 (`09e2106`): **security #51 green; CI #33 failed only in "Scan the image"** (the known `libc6`); unit 607, architecture 10, **integration 337, none failed or skipped**; compose and the bundle check green; the five mobile jobs and the OpenAPI check green. The leftover scan: every required needle found before the purge, none after; the user ID's `N` form stored nowhere (`purge-leftover-scan.txt` in the "emails" artifact). **Approved by the owner**, with one finding (push 4) |
| 4 | The owner's finding on push 3, **the late-write guard**: register and forgot (when the address has an account) and every failed login lock the account's row `FOR KEY SHARE` (`IAccountStore.LockExistingForKeyShareAsync`) in the transaction that writes, and write nothing if it's gone; an email-change request tells only an active holder. Then the plan's push 4: the restore in the email-link refusal test (`DELETE /v1/me` was already in the full matrix since push 2); the 2B2 whole-flow scrubbing test ending with the Sentry probe on a restore; the docs (PLAN §7, §10.2, §10.3, §10.4; ADR-0029; ADR-0020 with the guard; the backup pointer to ADR-0013). MCR digests unchanged at the start | backend: build, format, 965 tests (847 passed, 118 skipped: Docker), the coverage gate (613 unit); the invisible-character check and both script suites; `openapi.json` unchanged | PR #11 (`7202b37`): **security #52 green; CI #34 failed only in "Scan the image"** (CVE-2026-136270, `libc6` 2.39-0ubuntu8.12); unit 613, architecture 10, **integration 342** (the five new tests: the late-write guard for register, forgot and login, the restore refusals, 2B2's whole-flow scrubbing with its Sentry probe), none failed or skipped; compose and the bundle check green; the five mobile jobs and the OpenAPI check green. **Approved by the owner: no findings; 2B2's code is done** |
| 5 | The last docs and the deletion email's wording (owner): `account_deletion_scheduled` (en/ur) says the account can be kept until `{{until}}` and is removed for good after that (the purge runs daily at 03:30 UTC, so removal can come up to a day later; only the link stops exactly then), the link is to be opened before `{{until}}`, and a new paragraph, shown with and without the device line, tells someone who never made an account (item 7's resend reaches them) that they can ignore it and sign up once it's removed, or keep it with their own password; the resent-email test checks that paragraph in both languages. PLAN §10.2: a deactivated holder isn't told of an email-change request, and the caller's side is unchanged. The resume point: all 2B2 pushes done. MCR digests unchanged at the start | backend: build, format, 965 tests (847 passed, 118 skipped: Docker); the invisible-character check and both script suites | PR #11 (`bd18678`): **security #53 green; CI #35 failed only in "Scan the image"** (only `libc6`, CVE-2026-136270); unit 613, architecture 10, **integration 342, none failed or skipped**; compose and the bundle check green; the three mobile jobs and the OpenAPI check green |
| 6 | NuGet's three new advisories (see "NuGet advisories of 2026-12-12"): every Microsoft package at 10.0.15 moves to 10.0.16 (`build(deps)`); `Microsoft.Bcl.Cryptography` 10.0.16 referenced directly from `Kitaab.Infrastructure`. The Urdu `new_sign_in` and `account_deletion_scheduled` put straight quotes around the device name, as the other Urdu strings do (curly quotes aren't mirrored in right-to-left text; `fix(email)`). The Docker rule changed (owner): the Docker checks run locally before every push that changes backend code. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`) | **the first full local Docker run**: restore without NU19xx, `--vulnerable` empty, the license gate; Release build (0 warnings, 53 s), format (83 s), unit 613 with the coverage gate (34 s), architecture 10 (40 s); the API image (88 s); **integration 342 passed, 0 failed, 0 skipped** with `CI=true` and `KITAAB_API_IMAGE` (12 min 38 s); compose: ready in 5 s, postgres, seaweedfs and mailpit healthy, `minSupportedVersion` 0.1.0, the bundle applied the four migrations and its second run none, 155 currencies; `down` left no containers; the invisible-character check and both script suites; `openapi.json` unchanged | PR #11 (`423ff30`): **security #54 green; CI #36 failed only in "Scan the image"** (CVE-2026-136270, `libc6`); unit 613, architecture 10, integration 342, none failed or skipped; compose and the bundle check green; the three mobile jobs and the OpenAPI check green. **Merged** by the owner as `2d5accb` (see "2B2 close-out") |

**The first local Docker check** (2026-12-12, at `bd18678`, a check only): Docker Desktop 4.102.0 with the WSL 2
backend and memory capped at 6 GB (the engine reports about 5.8 GiB and 4 CPUs). It wasn't running at first
(`docker` couldn't reach `dockerDesktopLinuxEngine`) and answered once started. The MCR digests were unchanged.
The API image's build **failed in `dotnet restore`** on NuGet advisories (warnings are errors), and the host's
restore failed the same way, so the integration tests couldn't build and the compose stack's `--build` failed at
the same step. Without the `api` profile, postgres (18.7), seaweedfs and mailpit were healthy within 10 s.
Nothing tracked changed. `infra/.env` was made then from `.env.example` with `make-local-secrets.sh`
(git-ignored, never printed).

**NuGet advisories of 2026-12-12** (from .NET's 8 December patch; all fixed in 10.0.16). NuGet listed them after
CI #35 ran, which restored cleanly; `main` has the same packages:
- GHSA-47j5-f64q-w7xc (moderate): `Microsoft.AspNetCore.Identity.EntityFrameworkCore` and
  `Microsoft.Extensions.Identity.Core` up to 10.0.15;
- GHSA-fq9x-gv3c-8fxr (high): `Microsoft.Extensions.Identity.Core` up to 10.0.15;
- GHSA-jhxf-6qff-p2jg (high): `Microsoft.Bcl.Cryptography`, `System.Formats.Cbor` and `System.Text.Json` up to
  10.0.15.

**The fix** (owner, push 6, in PR #11): in push 2c the packages stayed at 10.0.15 because the fixes were in the
shared framework; NuGet's audit now flags the packages themselves, so they move now. All nine Microsoft packages
at 10.0.15 in `Directory.Packages.props` go to 10.0.16 (each checked on nuget.org first). `Microsoft.Bcl.Cryptography`
came in at 10.0.2 through `JwtBearer` → `Microsoft.IdentityModel.Protocols.OpenIdConnect`/`System.IdentityModel.Tokens.Jwt`
8.19.2 → `Microsoft.IdentityModel.Tokens` 8.19.2 (`dotnet nuget why`), and stayed there after the bump, so 10.0.16
is referenced directly from `Kitaab.Infrastructure`, as Newtonsoft.Json is (MIT; in the dependency list).
`System.Formats.Cbor` and `System.Text.Json` aren't restored as packages, so nothing flags them. After the fix:
restore has no NU19xx, `dotnet list Kitaab.slnx package --vulnerable --include-transitive` reports nothing, the
license gate passes, `openapi.json` is unchanged (no DTO regeneration). Not changed: the `dotnet-ef` local tool
(10.0.15; tools aren't in `Directory.Packages.props` and NuGet's audit doesn't cover them) and the migrations'
generated `ProductVersion` annotations (10.0.15; EF rewrites them with the next migration).

**Every write of an audit or outbox row about an account** (owner's request, push 4; by `audit.Add` and
`outbox.Add` in `Kitaab.Application`):
- **Under the account's row lock** (`FOR UPDATE`): deletion, restore, revert, the email-change request (the caller's
  own row) and confirm, verify, reset, Google sign-in (it locks the row and throws for a deactivated account before
  writing), password change, Google link and unlink, the purge itself.
- **Under the new `FOR KEY SHARE` guard**: register (an existing address), forgot (an existing address), a failed
  login (`sign_in_failed`, its own transaction).
- **Only for an active account, with no lock needed** (an active account can't be past `purge_after`): refresh (it
  throws for a deactivated account before writing, including the reuse event), re-auth, sessions, `/v1/me`, login's
  success path (a deactivated account throws first), resend (it writes only for an active, unverified account).
- **Changed**: the email-change request's `email_change_address_taken` to the holder of the address, now queued only
  for an active holder; a deactivated holder's row isn't locked there (locking it could deadlock two accounts
  changing to each other's addresses), and the dispatcher wouldn't send it to a deactivated account anyway.
- Nothing else writes an audit or outbox row naming a deactivated account.

**CI #32 on push 3** (`44a4600`): three integration tests failed, two causes, both in push 3's own code:
1. `A_failing_account_…` and `The_purge_skips_an_account_whose_row_…` (`PurgeAsync`): "The required column
   'purge_after' was not present in the results of a 'FromSql' operation". `ListDueAsync` aliased its columns
   `"Id"` and `"PurgeAfter"`, but the context uses the snake_case naming convention, so EF expects `id` and
   `purge_after` for the row type too. **A real bug in the purge**: it would have failed every run.
2. The leftover scan (`PurgeFlowTests.cs:269`, its wait for the purge job): `42883: operator does not exist: jsonb ~~
   unknown`. Hangfire.PostgreSql's `hangfire.job.invocationdata` is jsonb, so the test's `like` needs `::text`. The
   scan's "before" checks ran and passed first: every required needle was found, and both throttle rows existed.

**Decisions made while building push 3** (for the owner's review):
- **The pseudonym is a v7 UUID, not v4** (the plan said v4). The source rule `New_ids_are_uuid_v7` (PLAN §6.12) refuses
  `Guid.NewGuid()` anywhere, and it isn't weakened. A v7's time part is the purge time, which the `account_purged`
  event already records in `occurred_at`, so it reveals nothing more; its 74 random bits can't be linked back.
- **The failed logins of the leftover scan come after the deletion.** A successful sign-in or re-auth clears the
  address's delay, so failed logins before the last success would leave no throttle row to check. Login claims
  the attempt before it checks the password or the account, so a deactivated account's address still gets its row.
- **The index check is an `EXPLAIN` of the very statements the store runs** (`EfAccountPurgeStore.PseudonymizeAuditSql`
  and `DeleteOutboxSql`, run with parameters), with sequential scans off because the test tables are tiny: the plans
  must name `ix_audit_details_user_id`, `ix_audit_target`, `ix_audit_actor` and `ix_outbox_user`.
- **The scan's before/after report** (needle names, never values; tables with hits; the throttle rows by HMAC) is
  written to CI's "emails" artifact as `purge-leftover-scan.txt`. The user ID's `N` form is the one needle not
  required before the purge: every ID is stored as a uuid or as `D` text. It's still checked after.
- **A failure is reported by type and SQLSTATE only**: the job logs a warning with both and counts
  `kitaab.account_purge.failed` labelled with the exception type; the exception's message is never logged.

**CI #29 on push 2b** (`79a82dc`, 2026-12-09): the only failure is the image scan. Trivy found one HIGH
finding with a fix available: **CVE-2026-136270 in `libc6` 2.39-0ubuntu8.12** in
`aspnet:10.0.15-noble-chiseled-extra` (fixed in 2.39-0ubuntu8.13). Our .NET packages and the .NET runtime
were clean. Microsoft hadn't rebuilt the 10.0.15 tag (it still pointed at the pinned digest). `main` uses the
same image until this PR merges, so its next scan would fail the same way. Because the scan failed, the step
after it, "docker compose up, with the migrations and the API", was skipped: it hasn't run on 2B2 yet.
**The owner chose option A** (move to 10.0.16; not waiting for a rebuild, and not ignoring the CVE).
- The SDK image: Microsoft's 10.0 release metadata (`releases.json`) lists SDK **10.0.405** (and 10.0.116) for
  the 10.0.16 release of 2026-12-08, so the build stage moved to `sdk:10.0.405-noble`; the self-contained
  migration bundle takes its .NET runtime from there. `global.json` (10.0.401, `latestPatch`) is unchanged.
- Nothing is silenced: no `.trivyignore`, the scan's flags and severities unchanged.
- **The NuGet packages stay at 10.0.15 for Dependabot** (owner; **superseded on 2026-12-12**: they moved to
  10.0.16 in push 6, see "NuGet advisories of 2026-12-12"). 10.0.16 is a security release (23 CVEs). The
  fixes it describes are in the runtime and the ASP.NET Core shared framework (Kestrel, MVC binding and
  validation, TLS on Linux, System.Text.Json, ASP.NET Core Identity's text normalization CVE-2026-133289 and
  passkey limits CVE-2026-136581), which the runtime image now brings: our build doesn't ship
  `Microsoft.Extensions.Identity.Core`/`.Stores` or `System.Text.Json` itself (they aren't in the output; they
  load from the shared framework). The packages the app ships at 10.0.15 (JwtBearer, the EF Core packages,
  DataProtection.EntityFrameworkCore, Identity.EntityFrameworkCore, OpenApi) all have 10.0.16 versions, but the
  release notes tie no fix to them, and `dotnet list package --vulnerable` reports none. The SDK's NuGet fix
  (CVE-2026-136567) comes with SDK 10.0.405, in the API image's build stage; a development machine and the CI runners get it
  when their own SDK is 10.0.405 or later.

**CI #30 on push 2c** (`539f506`, 2026-12-09) and **the owner's decision**:
- **Cause** (owner's check): Ubuntu fixed CVE-2026-136270 in **USN-9730-1 on 8 December 2026** with `libc6`
  2.39-0ubuntu8.13, the same day .NET 10.0.16 shipped, so Microsoft's 10.0.16 images were built just before the
  fix and still carry 2.39-0ubuntu8.12.
- **Impact**, as Ubuntu describes it: a local privilege escalation through AT_SECURE (setuid) programs. It
  matters little here: the chiseled image has no shell and runs as a non-root user, and nothing is deployed
  until Phase 4.
- **Decision**: wait for Microsoft to rebuild the image. No ignore, no change to the scan, no packages added to
  the chiseled image. The NuGet packages stay with Dependabot.
- **The scan moves last** (push 2d), so a finding no longer skips "docker compose up, with the migrations and the
  API" and "The migration bundle is safe to run again". It still fails the job, so CI stays red until the
  rebuild.
- **Standing check** (owner): at the start of every push, read the MCR digest of
  `mcr.microsoft.com/dotnet/aspnet:10.0.16-noble-chiseled-extra`. When it's no longer `ec3eec86…`, pin the new
  digest (and the SDK image's current digest, if that changed too) in its own `build(deps)` commit, and say in
  the report whether it changed.

**Decisions and changed tests in push 2** (for the owner's review; the register-limit part was undone in 2b):
- **Existing tests changed to new rules**, none weakened: the forgot and register tests for a deactivated
  account now expect the fresh deletion email (item 7). Push 2 had also changed two limit tests for register's
  separate budget; 2b restored `main`'s versions.
- **The matrix and a successful delete**: a delete ends every session, so the "used reauthToken" case for
  `DELETE /v1/me` records the token's `jti` directly (as a parallel request that won would) and checks the 403
  and that nothing was deleted. In the verified-only test, the request without a token now goes first and the
  delete is the last row.
- **The deletion email's time**: the device paragraph says when and from which device it was deleted
  (`{{time}}`); the purge date is `{{until}}`. A resend has neither the device nor that time, so its paragraph
  goes (`{{if_device}}` marks it in the templates).
- **Correction to the plan's wording**: after the owner's revert, the attacker's Google account can't sign in
  to the owner's account, but signing in with it isn't a 401: its `sub` is no longer linked and its Gmail
  address has no account, so Google sign-in creates a separate new account, as for anyone. The test checks it
  never reaches the owner's account.
- **Audit events**: `account_deletion_requested`, `account_restored` and `account_deletion_email_resent` (with
  `via: register|forgot`); `email_reverted` gains `deletion_cancelled`.

### 2B2 plan (approved by the owner on 2026-12-09, with changes)

Builds on the 2B plan's "Deletion and purge" section and "Notes for 2B2". Where they differ, this plan wins.
Scope: `DELETE /v1/me`, the "Keep my account" restore, the revert cancelling a deletion, the deletion
emails, the purge, the retention jobs (F37, ADR-0020, ADR-0029).

**Found while planning** (fixed in push 2):
- **The dispatcher dropped `email_changed` for a deactivated account** (`GetRecipientAsync` returns null for
  one). Whoever confirmed a change and then called `DELETE /v1/me` before the dispatch stopped the owner
  from ever getting the revert link.
- **`refresh_reuse_detected` keeps the user ID in `details.user_id`** (`Refresh.cs`), so the purge must
  pseudonymize `details` too, not only `actor_id` and `target_id`.

**Owner's answers** (2026-12-09):
1. The reset stays as merged (password policy before the token). The restore checks the token first.
2. `account_deletion_scheduled` names the device that deleted the account, in `<bdi>`.
3. On the revert path, one email: `account_deletion_cancelled` with the 1-hour reset link.

**1. Deleting after an email change: the revert cancels the deletion.** The alternative, sending the
deletion email to the previous address too, was rejected: its "Keep my account" link would restore the
account under the attacker's address, which Forgot password could then take back.
- The revert works on a deactivated account while `now < purge_after` and its change record is unexpired.
  It does everything 2B1's revert does (old address back, password and every Google link removed, every
  session ended, a new stamp, change records and request deleted), and also clears `deactivated_at` and
  `purge_after`.
- It then sends `account_deletion_cancelled` (the address is back, the deletion is cancelled, set a
  password with this 1-hour reset link) instead of `password_reset_link`. The audit event is
  `email_reverted` with `deletion_cancelled: true`.
- **The restore keeps the `email_changes` rows**, so a later revert still wins.
- Tests, both orders (integration, with unit twins on the fakes):
  - The attacker changes the address, deletes, restores with "Keep my account", signs in and links a
    Google account. The owner's revert still wins: the old address back, no password, no `user_logins`,
    every session ended (`email_reverted`), including the attacker's new one. The attacker's password and
    Google sign-in get 401.
  - The owner reverts first: the attacker's "Keep my account" link gets the identical `token_invalid` body,
    and nothing changes.
  - The attacker confirms and deletes before the dispatch: `email_changed` is still sent, and its revert
    cancels the deletion.

**2. The purge leaves no ID behind.**
- **Audit events are kept, pseudonymized** (ADR-0020): one random v4 UUID per account, no mapping kept.
  - The account's rows are found by `actor_id`, `target_id` and `details->>'user_id'` (indexed), never by
    a text search of `details`, which would read every audit row for every purged account (owner's change
    1). In those rows, the ID is replaced in `actor_id`, `target_id` and anywhere in `details`.
  - **The rule, written in `AuditEvent`'s doc comment**: a user ID goes in `details` only under the key
    `user_id`. The leftover scan catches anything else.
- **The purge job takes no user ID**: a recurring job with no arguments that sweeps every account past
  `purge_after`. A failure on one account is caught in the job and logged with only the exception type and
  the SQLSTATE (Npgsql's `Detail` can quote key values), so no ID reaches Hangfire's state, the logs or
  Sentry.
- **The leftover scan** (integration): every table of every non-system schema, from
  `information_schema.tables` (so later schemas are covered), with `x::text ilike any(@needles)` over the
  whole row. It runs in a host with Hangfire on, after the dispatches went through Hangfire and the purge
  job was triggered through Hangfire, so `hangfire` holds real job rows.
  - **Needles**, each unique to the purged account (owner's change 3, corrected 2026-12-09): the user ID in
    `D` and `N` formats, the current and every old address, the Google address
    (`user_logins.provider_display_name`), the device name and the device ID (which stays the same across
    accounts on a phone). The purged user gets its own device ID, never shared with another user in the
    same test, so the scan can't match another account's session by chance.
  - **The login-throttle row for every address** (current and old) is checked gone by its HMAC: a text
    search can't find a hashed address.
  - **The purge's own logs and traces** are checked for the user ID and every address (owner's change 4).
- **What stays** holds no user ID: the pseudonymized audit rows, and session IDs as targets of
  session-level audit events (random IDs whose rows are gone). Database backups: ADR-0013 (up to 60 days
  after deletion).

**3. The restore** (`POST /v1/auth/account/restore {userId, token, newPassword}` → 204): anonymous (the
token is the proof), the email-link rate class, no device headers (added to `DeviceHeaders`' exemptions).
- **Its own token path** (owner's change 5): the kind `RestoreAccount`, bound to the stamp after the
  deletion and the address, expiring exactly at `purge_after`, created only for a deactivated account.
  `CreateLinkTokenAsync` keeps refusing deactivated accounts for every other kind.
- **Order**: the token check without a lock (payload, user ID, deactivated, `now < purge_after`, binding);
  then the password policy and HIBP (with a valid link, a weak password gets the `password_*` 400s and the
  link stays usable); the hash with nothing open; then a short transaction that locks the row and checks
  everything again with a fresh clock reading.
- **In the transaction**: `deactivated_at` and `purge_after` cleared; the password set through the link (the
  address verified, `password_unconfirmed = false`) with a new stamp; the unproven Google links removed;
  the login delay cleared; `email_changes` kept; `account_restored`; an audit event.
- **Every refusal is the single `token_invalid`**: malformed, tampered, another kind, another user's, at
  or after `purge_after`, used, a rotated stamp, an active account, a purged account.

**4–6.** The Google address is a scan needle. **The reservation ends with the purge** (it deletes
`email_changes`; the test then registers the old address and gets an account); deactivation keeps those rows
and deletes only the pending request. **Lock order**: `DELETE /v1/me`, the restore and the purge take only
the row lock (they claim no address; the purge only releases); the revert keeps 2B1's order (addresses,
then the row).

**7. A fresh restore link from register and forgot** (owner's decision; replaces the 2B plan's "register,
forgot and resend: 202 with no email"). Anyone can register someone else's address, re-authenticate with
their own password and delete at once; the real owner would then be locked out of their address for 30
days with one email, maybe in spam, as their only way back.
- `POST /v1/auth/register` and `POST /v1/auth/password/forgot` on a **deactivated** account send a fresh
  `account_deletion_scheduled` (a new "Keep my account" link) to its current address. Always 202, with
  the same timing as today. `/email/resend` stays silent. An address reserved by another account's change
  record stays silent (2B1's rule).
- **Limits** (the reviewer's correction, 2026-12-09, push 2b): Register and forgot keep the shared per-address
  limit (3 an hour, `IEmailRateLimiter`), taken for every address before the lookup, as since 2A, so its 429
  says nothing about the address. Item 7 changes no limit. (Push 1 and push 2 had given register a separate,
  silent budget because an earlier instruction misread `main` as register not taking the shared limit; on
  `main` (`Register.cs:58` at `a25e9c2`) it already did. Push 2b put `main`'s rule back exactly.)
  - Tests (unit): register takes the shared limit exactly once for a new, an active, a deactivated and a
    reserved address, before the lookup and the hash, and not again on the race retry; with the limiter full,
    it answers 429 for all four alike, before any hash, account or email.
- A resent email has no session behind it, so it leaves out the "deleted from this device" line (tested in
  both languages).
- Tests: someone registers A and deletes; the owner registers A, gets the email and restores (verified,
  `password_unconfirmed` false, the first person's password 401). Forgot on a deactivated account sends
  it; a reserved address sends nothing. The "same 202 and timing" checks include the deactivated case. The
  limit tests are listed under Limits.

**8. The matrix and scrubbing.** `DELETE /v1/me` (`delete_account`) gets the full matrix (anonymous, another
user including B's reauthToken with A's access token, a revoked session, a deactivated account, every bad
reauthToken including a used one, a reauthToken as the bearer; an unverified account allowed) and joins the
lists' coverage test. The restore joins the email-link refusal test. The 2B2 whole-flow scrubbing test
(register, verify, re-auth, delete, the deletion email, restore, re-auth, delete again) ends with the Sentry
probe: a restore with a valid link while `ThrowingPasswordHashing` is armed. Every secret is letters, digits
and spaces only.

**The dispatcher and deactivated accounts** (owner's change 5):
- `email_changed` is sent whatever the account's state.
- `account_deletion_scheduled` is sent only while the account is still deactivated (a restore before the
  dispatch sends no "will be deleted" email with a dead link).
- Everything else is skipped as today. Tested: a `new_sign_in` queued just before the deletion isn't sent.

**Deletion** (`DELETE /v1/me`, signed in and `delete_account`; verification not required) → 202, one
transaction: the `jti` consumed; `deactivated_at`, `purge_after = now + 30 days` and a new stamp (every older
link dies, a previous restore link too); every session ended (`account_deactivated`), revoking every refresh
token and erasing the kept copies; the pending request deleted, `email_changes` kept; an audit event;
`account_deletion_scheduled` with the deleting session's ID. Elsewhere: login and Google → 401
`auth_account_deactivated`; every email link → `token_invalid` except the restore and the revert.

**The 30-day edge.** The restore and the revert are refused once `now ≥ purge_after`, checked again under the
row lock, whether or not the purge has run (for the revert this is redundant: its 7-day record expires
first). The purge locks each row with `SKIP LOCKED` and checks `deactivated_at is not null and purge_after
<= now` again; a restore or revert holding the row makes it skip the account (and clears `purge_after`), and
a purge holding it makes the restore wait and find no row (`token_invalid`). Tests (`FakeTimeProvider`): a
restore one tick before succeeds, at `purge_after` it's refused without a purge, a purge skips a row another
transaction holds, a restore after the purge is `token_invalid`.

**The purge** (daily, 03:30 UTC):
- **Order and failures** (owner's change 2): candidates in order of `purge_after`, then `id`, always after
  the last one seen, in batches of 50, one transaction per account. A failing account is skipped in this
  run and tried again the next day, so it can't stop the run or make it loop. Failures are counted in a
  metric and a warning, with no IDs. Tested with one account that always fails while the others are purged.
- **Each account**: the row locked and checked again; audit rows pseudonymized; its outbox rows
  (`payload->>'userId'`); the login-throttle rows of its current and old addresses; `email_change_requests`
  and `email_changes`; `IAccountPurgeStep`s (later phases); the user, with the cascade (`used_reauth_tokens`,
  `user_plans`, refresh tokens, sessions, `user_logins`, `user_tokens`, `user_claims`); `account_purged`
  against the pseudonym. Logs carry counts only.
- Tests: the approved list (the edge, a re-run is a no-op, other users untouched, two pseudonyms, one
  account's failure rolls back only it) plus the scan.

**Retention** (daily, 04:00 UTC): audit events 12 months; processed outbox rows 7 days; refresh tokens 30 days
after expiry; expired `email_change_requests` and `email_changes`; `used_reauth_tokens` after their expiry.

**Migration `AccountPurge`** (merged migrations untouched): `ix_users_purge_after` (partial), the audit
indexes for `target_id`, `occurred_at` and a partial expression index on `details->>'user_id'`, an outbox
index on `payload->>'userId'` and one for processed rows. Each is checked against the existing indexes while
building; the migration test covers the upgrade from 2B1's schema.

**Emails** (en/ur, in the previews, any address or device name in `<bdi>` asserted in both languages; Urdu
listed below for review; `/restore-account` joins 2F's pages):

| Type | To | Contents |
|---|---|---|
| `account_deletion_scheduled` | the deactivated account's address | the purge date, the device that deleted it (left out when resent from register or forgot), the "Keep my account" link (`/restore-account`) |
| `account_restored` | the account's address | restored and a new password set; if this wasn't you, reset your password |
| `account_deletion_cancelled` | the restored address | the address is back and the deletion cancelled; set a password (1-hour link, `/reset-password`) |

**Docs** (owner's change 6):
- PLAN §10.3: a row for `POST /v1/auth/account/restore`; the revert row says it also cancels a pending
  deletion; the `POST /v1/auth/google` row lists `409 auth_link_requires_sign_in`.
- PLAN §7: retention rows for `email_change_requests`, `email_changes` (7 days) and `used_reauth_tokens`
  (after expiry).
- PLAN §10.2: the deactivated-account rules, including item 7. §10.4: the restore in the email-link class
  and the device-header exemptions (register's limit is unchanged: Register and forgot keep the shared
  per-address limit (3 an hour, `IEmailRateLimiter`), taken for every address before the lookup, as since 2A,
  so its 429 says nothing about the address. Item 7 changes no limit).
- ADR-0029: the "Keep my account" link lasts until `purge_after`; the revert cancels a deletion;
  `email_changed` reaches a deactivated account; item 7.
- ADR-0020: `details` pseudonymized; no user ID in job arguments.
- Database backups: a pointer to ADR-0013, no new text.

**Pushes** (each after build, format, `dotnet test`, the coverage gate, the invisible-character check after
every `git add`, and the script tests; CI read with `gh`, reported, then the owner's review):
1. This plan and the records.
2. Migration `AccountPurge`; `DELETE /v1/me`; the restore; the revert on a deactivated account; the
   dispatcher rules; item 7; the three emails; `openapi.json` and mobile's DTOs in the same commit.
3. The purge, retention, and the scan, edge, race and failing-account tests.
4. The matrix, the refusal and scrubbing tests, and the docs.

**Risks**: CI is the first to run the Docker tests (pushes per part). The whole-row `::text` scan is slow on
big tables, which only matters in a test database. Register and forgot keep the shared per-address limit
(3 an hour, `IEmailRateLimiter`), taken for every address before the lookup, as since 2A, so its 429 says
nothing about the address. Item 7 changes no limit (the reviewer's correction: an earlier instruction misread
`main`).

**For push 3** (reviewer, 2026-12-09): the purge's queries use exactly `details ->> 'user_id' = '<id>'` and
`payload ->> 'userId' = '<id>'`, the same expressions as the partial indexes `ix_audit_details_user_id` and
`ix_outbox_user`, with no cast on the column side, or PostgreSQL won't use those indexes.

### 2B1 progress (branch `phase-2-backend-account`)

| Push | Contents | Local checks | CI |
|---|---|---|---|
| 1 | The approved plan (`9436f5b`) | invisible-character check and its tests, `ci_changes_test.sh` | docs only |
| 2 | Migration `AccountAndEntitlements` (every 2B1 table, the `free` plan, the `user_plans` backfill); Google sign-in (`POST /v1/auth/google`), the linking rule, the validator and key cache; the two Google emails (en/ur); plan rows for new accounts; mobile DTOs regenerated | backend: build, format, 732 tests (669 passed, 63 skipped: Docker), the coverage gate; mobile: format, analyze, 493 tests | **green** on PR #10 (`8bd066f`): CI #15 and security #33; unit 486, architecture 10, integration 236, none skipped |
| 2b | The owner's review of push 2: Google authority (`GoogleAuthority`), `409 auth_link_requires_sign_in`, `user_logins.inbox_proven` (default false; `AccountAndEntitlements` amended on this branch, with the owner's OK), the reset removing unproven links, the signed-in verify proving them, the signed-out verify refused for Google sign-ups without authority (`verify_requires_sign_in`), `verify_email_in_app`, the clearer `google_linked` | backend: build, format, 769 tests (703 passed, 66 skipped: Docker), the coverage gate; the invisible-character check and both script suites | **green** on PR #10 (`a768485`): CI #16 and security #34; unit 515, architecture 10, integration 244, none skipped. **Approved by the owner** |
| 3 | The owner's review of 2b (item 1: without authority, `auth_link_requires_sign_in` whatever the account's state); re-auth (`POST /v1/auth/reauth`, ADR-0028); `GET`/`PATCH /v1/me`; `POST /v1/me/password` (removes unproven links and names them); `POST`/`DELETE /v1/me/google`; the emails `password_changed`, `password_added`, `google_unlinked` (en/ur); the matrix rows for the new endpoints (behaviour tests in push 5); both back-door tests end to end; mobile DTOs regenerated | backend: build, format, 831 tests (752 passed, 79 skipped: Docker), the coverage gate; mobile: format, analyze, 493 tests; the invisible-character check and both script suites | **green** on PR #10 (`ce02143`): CI #17 and security #36; unit 549, architecture 10, integration 272, none skipped. **Approved by the owner** |
| 4 | Email change and revert (ADR-0029): `POST /v1/me/email`, `/v1/me/email/confirm`, `/v1/me/email/revert`; the emails `email_change_verify`, `email_change_requested`, `email_change_address_taken`, `email_changed` (en/ur); the owner's review of push 3 (a confirmed change makes every remaining Google link unproven; the confirm never proves one); the signed-in verify proving links only for an account without a password; mobile DTOs regenerated | backend: build, format, 868 tests (782 passed, 86 skipped: Docker), the coverage gate; mobile: format, analyze, 493 tests; the invisible-character check and both script suites | **CI #18 failed** (7 integration tests: `53300: sorry, too many clients already`, test infrastructure; see below), fixed in `03db50e`: **CI #19 and security #38 green**; unit 563, architecture 10, integration 295, none skipped. **Reviewed by the owner: right, with two findings** (push 4b) |
| 4b | The owner's review of push 4. Finding 1: an unexpired change record reserves its old address for the account's revert (register: same 202, nothing created or sent; Google sign-up: `auth_link_requires_sign_in`; another account's change: taken; the account itself may change back), with `ix_email_changes_old_normalized_email` (`AccountAndEntitlements` amended: the diff is only that index) and a per-address advisory lock in register, Google sign-up, confirm and revert. Finding 2: the pending request is always written, the notice always names the typed address, and only a free address gets the confirm link (`OtherUserId` removed) | backend: build, format, 880 tests (790 passed, 90 skipped: Docker), the coverage gate; the invisible-character check and both script suites; `openapi.json` unchanged | `4181af1`: **startup failures** during GitHub's Actions outage (CI #20, #21, security #39; no job ran). Fresh runs: **security #40 green, CI #22 failed** with 3 of 299 integration tests (unit 571, architecture 10 passed); see below. Fixed in push 4c |
| 4c | 4b's CI and the owner's deadlock finding: **one lock order** (address locks, then the account row; the rule on `IAddressLocks`); Google sign-in takes its address lock first on every path, before the `sub` lookup (the parallel first sign-in regression); the confirm and the revert read without a lock, lock the addresses, lock the row and re-check (a changed address, request or record is `token_invalid`); the unit-test fakes fail an address lock taken after a row lock; two integration tests updated to 4b's rules | backend: build, format, 886 tests (796 passed, 90 skipped: Docker), the coverage gate; the fakes' check fails 10 tests on the old confirm/revert order and the new race test fails on the old Google order with CI's `auth_provider_conflict`; the invisible-character check and both script suites; `openapi.json` unchanged | **green** on PR #10 (`f671c21`): CI #23 and security #41, all 11 checks; unit 577, architecture 10, integration 299, none skipped. **Approved by the owner** |
| 5 | `GET /v1/entitlements` (`{plan, features, quotas}`, `Cache-Control: private, no-cache`; mobile DTOs regenerated); **a fix found by the matrix**: the re-auth filter also refuses an already-used `jti` (see below); the matrix for every 2B1 endpoint (a session revoked from another device, a deactivated account, a reauthToken as the bearer, every bad reauthToken on every reauth endpoint, an unverified address, another user's token) and a test that the lists cover every signed-in and reauth row; the email-change links refusing every wrong token with one identical answer; the scrubbing of 2B1's secrets in logs, traces, Sentry, audit events and Hangfire's stored jobs; the entitlement flows | backend: build, format, 898 tests (799 passed, 99 skipped: Docker), the coverage gate; mobile: format, analyze, 493 tests; the invisible-character check and both script suites | `d9e04d4`: security #42 green; **CI #24 failed** with 2 of 309 integration tests (unit 579 and architecture 10 passed), both mistakes in the new tests (see below). Fixed in push 5b |
| 5b | CI #24's two test fixes; PLAN §10.2 and ADR-0028 note that a body that doesn't bind is ASP.NET Core's 400 before the filters | backend: build, format, 898 tests (799 passed, 99 skipped: Docker); the invisible-character check | **green** on PR #10 (`f900317`): CI #25 and security #43, all 11 checks; unit 579, architecture 10, integration 309, none skipped. The owner agreed with both test fixes (2026-12-08) |
| 5c | The owner's review of 5b. **The Sentry check now runs on a real error event**: both whole-flow scrubbing tests (2A's and 2B1's) end with a request that hits an unhandled exception whose message holds the password (a wrapper of `IPasswordHashing`, armed for one hash): 2B1's is a signed-in `/v1/me/password` with a valid `X-Reauth-Token`, 2A's a reset with a fresh link's token. Each asserts the envelopes aren't empty and hold `ScrubbingProbeException`, then runs the secrets check on them; breadcrumbs are kept in these tests (production keeps none), so the earlier requests' ride along. The test class joins the Sentry collection (one SDK per process). **The previews name an address** (`ali.new@example.com`) in `email_change_requested` and `email_changed`, asserted inside `<bdi>` in both languages | backend: build, format, 898 tests (799 passed, 99 skipped: Docker), the previews rendered locally; the invisible-character check | **green** on PR #10 (`3edd2a4`): CI #26 and security #44, all 11 checks; unit 579, architecture 10, integration 309, none skipped. Both whole-flow tests saw the probe's error event and no secret in it. **Approved by the owner**, with two last changes (5d) |
| 5d | The owner's review of 5c: the probe password is letters, digits and spaces only (`"the probe secret pass 9393"`), since a JSON encoder may write an apostrophe as the escape `\u0027`, which a plain `ShouldNotContain` wouldn't match; the owner's Urdu wording in `ur.json` for `email_change_requested`, `email_changed` and `email_change_address_taken`, and "Google سائن اِن" as a noun in `google_linked`, `google_unlinked` and `email_changed` (the English is unchanged) | backend: build, format, 898 tests (799 passed, 99 skipped: Docker), the previews rendered locally; the invisible-character check | **green** on PR #10 (`1ba78fb`): CI #27 and security #45, all 11 checks; unit 579, architecture 10, integration 309, none skipped (recorded in 2B2's first docs commit). **The owner merged PR #10** with the merge commit `a25e9c2`: CI #28 and security #46 green on `main`, all 11 checks, the same counts |

**CI round on push 5** (`d9e04d4`, CI #24), two failures in the new matrix tests, both the tests' own mistakes:
1. `Another_users_token_only_ever_reads_or_changes_its_own_account` (`IdentityHost.cs:181`, from line 334:
   `HttpStatusCode.Unauthorized should be HttpStatusCode.OK`, `auth_invalid_credentials` from
   `/v1/auth/reauth`). The test changed Sara's password, then re-authenticated with the old one. Fixed: it
   uses the new one.
2. `Every_reauth_endpoint_refuses_every_bad_reauthToken_with_403_before_the_body_or_the_work` (line 278:
   `HttpStatusCode.BadRequest should be HttpStatusCode.Forbidden`, "POST /v1/me/password, used, with a bad
   body"). The test sent every endpoint one body with all three endpoints' fields. The API refuses unknown
   fields (`UnmappedMemberHandling.Disallow`), and ASP.NET Core refuses a body that doesn't bind before any
   endpoint filter runs, so that 400 comes before the reauthToken is looked at, whatever the token. That's
   the request's shape, not its content, and it reveals nothing about the token, so the code stays. The
   test now sends each endpoint its own well-formed body that the handler would refuse (`newPassword:
   "short"`, `newEmail: "not an address"`, an empty `idToken`), and a used token must still get 403. The
   other "used" cases (the unlink with nothing linked, the second link) already passed in CI #24, so the
   filter fix works. PLAN §10.2 and ADR-0028 now name the binding exception.

**Push 5's matrix found one wrong behaviour, fixed in the code**: a used reauthToken passed the endpoint
filter (it checked signature, type, expiry, user, session and purpose) and was refused only when the
handler tried to spend it, so a handler that decided something first answered for it: `DELETE
/v1/me/google` with nothing linked answered 204, `POST /v1/me/google` with Google already linked 409, and
`POST /v1/me/password` with a bad body 400. The approved order is 403 `auth_reauth_required` before the
body and the work. Now the filter also looks the `jti` up in `identity.used_reauth_tokens` (a read; the
handler's insert stays the guard against two parallel uses). PLAN §10.2 and ADR-0028 say so.

**CI round on push 4b** (`4181af1`, 2026-12-07):
- **The first runs never started.** CI #20 and security #39 (created 19:28:11 UTC) ended in
  `startup_failure` within seconds, with no jobs; CI #21 (19:53:56 UTC) too. GitHub's status page showed
  Actions as "Major Outage" ("Disruption with GitHub Actions", investigating from 19:29 UTC). `.github`
  was unchanged since the green `03db50e`. The owner started fresh runs after GitHub recovered.
- **The fresh runs**: security #40 green; CI #22 failed with 3 of 299 integration tests (unit 571 and
  architecture 10 passed). Docker isn't available here, so 4b's integration tests ran first in CI:
  1. `EmailChangeFlowTests.A_taken_address_gets_202_its_owner_is_told_and_nothing_can_be_confirmed`
     (line 222: `True should be but was not`). The test still asserted no request row for a taken
     address; since 4b's finding 2 the request is always written. **Test updated**: the row exists, and
     no confirm link went to the taken address.
  2. `EmailChangeFlowTests.After_a_change_a_proven_Gmail_link_still_signs_in_but_Forgot_password_on_the_new_address_removes_it`
     (line 292: `HttpStatusCode.Conflict should be but was not` from its 200 check). Once the link is
     gone, a Google sign-in with the old Gmail is a sign-up with an address reserved for the account's
     revert, so it's `409 auth_link_requires_sign_in`: 4b's finding 1 working. **Test updated** to
     expect that, and that no account was created.
  3. `AccountFlowTests.Two_parallel_first_sign_ins_with_one_Google_account_make_one_account` (line 265:
     one request got `409 auth_provider_conflict`). **A real regression from 4b**: Google sign-in looked
     up the `sub` link before taking the address lock, so the second request waited on the lock with a
     stale "not linked", then found the account by its address with Google already linked. **Fixed**: the
     address lock comes first, on every path. A unit test reproduces it (the first request's link
     appears while the second waits on the lock) and fails on the old order with the same error.
  - No other integration test depended on what 4b changed: the other email-change tests are 4b's own
    (they passed), and the remaining `ShouldNotBe(userId)` Google sign-ins use intruder addresses that
    were never an account's address.
- **The owner's deadlock finding** (review of 4b, 2026-12-08): Google sign-in took the address lock and
  then the account row, while the confirm and the revert took the row and then the address locks. Two
  such transactions could wait on each other until PostgreSQL's deadlock detector killed one. Now
  there's one order everywhere (PLAN §10.2, the comment on `IAddressLocks`). The other handlers that
  lock the account row (link Google, the password change, the email-change request) take no address
  lock, and register takes no row lock, so only the confirm and the revert changed.

**CI round on push 4** (`1c0f895`, CI #18; security #37 green): Backend failed with 7 of 295 integration
tests, all in `AccountFlowTests`, all at the same line: `Npgsql.PostgresException : 53300: sorry, too
many clients already`, thrown while creating the test's database (`PostgresServer.NewMigratedDatabaseAsync`,
`PostgresServer.cs:31`), before any assertion. Unit (563) and architecture (10) passed, as did every
mobile job. **Cause**: test infrastructure, not the code under test. Every test gets its own database
and so its own Npgsql pools, whose idle connections stay open for Npgsql's default 300 s. Push 4's
new Docker tests pushed the idle connections of finished tests past PostgreSQL's 100. **Fix**: the test
databases' connection strings close idle connections after 5 s (`ConnectionIdleLifetime = 5`,
`ConnectionPruningInterval = 2`). The leak itself is fixed rather than hidden by raising the server's
limit; no test or production code changed. Docker isn't available here, so the next CI run is the
check. **It was**: CI #19 on `03db50e` is green, all 295 integration tests passing.

**The owner's review of push 4** (2026-12-08): the `inbox_proven` demotion, the confirm never proving a
link, the narrowed signed-in verify and the revert are right. Two findings, fixed in push 4b:
1. **The revert could be blocked by taking the old address.** Right after confirming, whoever changed it
   could register the old address (registration creates an account at once) or sign up with Google
   using it, and the owner's revert link would answer `409 email_address_taken`. Now an unexpired change
   record reserves its old address for that account, whatever the account's state (PLAN §10.2, ADR-0029).
   Beyond the index, it needed a lookup and a per-address advisory lock (`pg_advisory_xact_lock`). The
   lock is what stops a register from slipping in between the confirm's check and its commit. It also
   changes the approved 2B2 plan: deactivation must keep `email_changes` rows (see "Notes for 2B2").
2. **`POST /v1/me/email` showed the caller whether the new address had an account.** A free address
   replaced the pending request while a taken one left it, and the notice named the typed address when
   free but the holder's stored address when taken. Now the request is always written (replacing the
   older one), the notice always names the typed address (`EmailChangeId` in both payloads), and only a
   free address gets the confirm link. `OtherUserId` is gone. The holder's email uses its own user ID.

**The owner's review of push 3** (2026-12-07): the code is approved, including ending every other
session on unlink. Addition, built in push 4: `inbox_proven` means proof for the account's **current**
address, so a confirmed email change removes the unproven links and sets every remaining one to false.
The confirm never proves a link, even with the same account's access token, which only clears
`password_unconfirmed`. Checked: nothing else sets a link back to true. Google sign-in by `sub` doesn't
touch it, `POST /v1/me/google` refuses an account that has Google, and the automatic link never runs for
a linked `sub`. The one setter, the signed-in verify, is unreachable after a confirm (the account is
verified and the stamp rotated), and push 4 also narrows it to accounts without a password, so the
guarantee doesn't depend on that. The cost to an honest user is recorded in PLAN §10.2: after changing
their address, their Google link goes at the next password reset or change, and the answer names it.

**Decisions made while building push 4** (PLAN §10.2):
- **The notice to the current address names the new address in both cases.** The outbox payload stays
  IDs only: the pending request's ID when the address is free, and the ID of the account that holds it
  when it's taken. That address is the one the requester typed, so naming it back reveals nothing.
- **The address-taken email goes to the holding account's own address**, through its user ID, and is
  skipped if that account is deactivated (the requester sees 202 either way).
- **An older request's confirm email is skipped if a newer request replaced it**, and its link fails
  (the binding is to the new address).
- **The revert link stays valid until the change record expires** (7 days from the confirm), whenever
  the notice was sent.

**Decisions made while building push 3** (recorded in PLAN §10.2):
- **`DELETE /v1/me/google` also ends every other session** (reason `user_revoked`). It's the "if it wasn't
  you" step in `google_linked`, and a Google account linked by someone else may already have a session.
  An honest user removing their own Google sign-in therefore signs out their other devices too;
  `google_unlinked` says so.
- **The link stores the Google account's address** as its display name (`user_logins.provider_display_name`),
  so `/v1/me` and the password-change answer can name it. It's the user's own data, shown only to them,
  and the 2B2 purge deletes it with the row.
- **`POST /v1/me/password` answers `200 {removedSignInMethods}`** instead of 204, so the app can name the
  removed Google sign-in (owner's review of push 2, item 2).
- **`DELETE /v1/me/google` doesn't require a verified address** (owner: signed in and a reauthToken);
  `POST /v1/me/google` does (PLAN §2.4).
- **The `/v1/me` route templates are `/v1/me/`** (a route group with an empty pattern, like
  `/v1/sessions/`). The URL `/v1/me` works; only the matrix keys show the slash.

**The owner's review of push 2b** (2026-12-07): the authority rule, the in-app verify rule,
`inbox_proven`, the reset removing unproven links, the regenerated migration and the new emails are
approved, with two additions:
1. Without authority, the Google sign-in answer reveals nothing about an existing account: always `409
   auth_link_requires_sign_in`, whether that account is deactivated, linked to another Google account or
   unverified. A linked `sub` works as before (done in push 3, with tests).
2. **For 2C and 2F**: an in-app verify needs App Links, which arrive with the website in Phase 4. Until
   then, and for anyone whose email app opens the link in a browser, the website's verify page explains
   `verify_requires_sign_in` in plain words: open the link on the phone where you're signed in, or use
   Forgot password, which verifies the address but removes the Google sign-in that wasn't confirmed
   (Google can be added again from Settings). The app's and the website's texts say the same thing.

**The owner's review of push 2** (2026-12-07): the validator, the key cache, the linking table and the four
deviations are approved. One gap was found: Google is only authoritative for Gmail and its own Workspace
domains, so automatic linking to an existing account could hand it to someone who once had the address.
Approved fix (option B of two, PLAN §10.2):
- An existing account is linked automatically only with authority. Otherwise the owner links while
  signed in, after a password re-auth (`POST /v1/me/google`, push 3).
- Links carry `inbox_proven`; proving the inbox through an emailed link, and a password change, remove
  the unproven ones.
- Google re-auth needs no authority rule: it never looks anything up by address, only the `sub` already
  linked to the caller.
- Owner's additions:
  - `DELETE /v1/me/google` with an `unlink_google` re-auth (password or Google), only if a password remains,
    with a security email and an audit event (push 3; matrix row in push 5).
  - `/v1/me/password` also removes unproven links, and its response names the removed link (push 3).
  - `google_linked` says what to do if it wasn't the owner.
  - The `/v1/me/google` row of the `inbox_proven` table: proven only when the Google address equals the
    account's address and Google is authoritative for it.
  - The accepted Forgot-password risk for unverified accounts, recorded in PLAN §10.2.
  - The signed-out verify rule for Google sign-ups without authority (Claude's recommendation: the
    in-app-only variant, enforced on the server; no table, column or endpoint).
- **Push 3 must also include these end-to-end tests**: a stolen session with the password links a second
  Google account, the owner changes the password, and that Google account can no longer sign in; someone
  who knows the password links their own Google account, the owner uses Forgot password, and the link is
  gone. (Push 2b tests the same removals through the reset and with links written directly.)

**Notes for 2C (the app)**, in addition to those under "2A code review fixes":
- Before a password change, the app warns that it also removes Google sign-in for that address, which can
  be added again afterwards (the response names the removed link).
- The "verify your email" banner says that until the address is confirmed, anyone with access to that
  inbox can reset the password and take the account (PLAN §10.2 accepted risk).
- Verify links for a Google sign-up without authority work only when opened in the signed-in app; the
  website page (2F) shows `verify_requires_sign_in` as "open this link in the app". Until App Links arrive
  with the website (Phase 4), and for email apps that open links in a browser, the page also offers
  Forgot password, which verifies the address but removes the unconfirmed Google sign-in (it can be
  added again from Settings); the app and the website use the same words (owner's review of 2b, item 2).
- Re-authenticate right before each sensitive action and send the reauthToken once, in `X-Reauth-Token`
  (ADR-0028); after five wrong passwords the session ends (`auth_session_revoked`).
- After a password change, show `removedSignInMethods` (the Google address), with how to add Google again.
- After an email change, warn before the next password change that it removes Google sign-in (the old
  proof was for the old address), as for a password change; it can be added again from Settings (PLAN
  §10.2, owner's review of push 3).

**Notes for 2B2** (owner, 2026-12-07):
- The "Keep my account" restore link sets a new password through an emailed link, so it must also remove
  unproven Google links.
- Deletion after an email change: an attacker who changed the address can delete the account inside the
  7-day revert window, and the "Keep my account" link then goes to the attacker. Within the purge window,
  the revert link must also work on a deactivated account and cancel the deletion (or the deletion email
  must also go to the previous address while its revert is valid). Decide which in 2B2's plan.
- The purge's leftover-ID scan must also search text and jsonb columns (the outbox payload, Hangfire's
  job arguments) for the user's ID as a string, not only `uuid` columns.
- **Deactivation keeps the account's `email_changes` rows** (a change to the approved plan below, which
  said they are deleted): while unexpired they reserve the old address for the revert, whatever the
  account's state, and the deletion cancel relies on them (owner's review of push 4). The pending
  request may still be deleted. The purge deletes them with the account; the retention job after 7 days.

Found while building push 2 (recorded in PLAN §10.2):
- **Google's keys aren't cached by IdentityModel's `ConfigurationManager`**: in 8.19.2, its
  `RequestRefresh` only starts a background refresh once keys exist, so the approved "refresh on an
  unknown `kid`, then retry" would retry with the old keys. A small cache of ours on the injected clock
  does exactly what the plan says. The behaviour is as approved; only the mechanism changed.
- **`azp`**: Google's pages (read 2026-12-07) don't say what `azp` holds in the Credential Manager flow.
  The approved strict rule stays (`azp` required and one of our Android clients), and is checked on the
  phone in 2C. **Checked on 2026-12-14** (2C stop B): Credential Manager's token passed it (no "rejected"
  line), so the rule stays as it is.
- **The startup message** when Google's client IDs are missing is information in Development and
  Testing (expected until 2C) and a warning elsewhere. As a warning everywhere, it broke
  `ClientDisconnectTests`, which rightly expects no warnings from a normal host.
- **The revert link (push 4) is bound to a random stamp kept with each change**, not to the account's
  security stamp. Otherwise an attacker who changed the address could kill the owner's revert link by
  then changing the password, which rotates the stamp. The behaviour is as approved.

### 2B plan (approved by the owner on 2026-12-07)

Scope: PLAN §10.3 (Google, re-auth, `/v1/me`, password, email change, deletion, entitlements), §19
Phase 2 items 1, 2, 8, 11 and 13, SPEC F2, F36 and F37, ADR-0012 and ADR-0020. **Data export
(`/v1/me/exports`, F30) is Phase 6 item 6 and isn't built in 2B.**

**Owner's answers** (2026-12-07):
1. A deletion **can be cancelled** within the 30 days, only through a "Keep my account" link in the
   deletion email: `POST /v1/auth/account/restore {userId, token, newPassword}` restores the account and
   sets a new password. The link lasts until the purge and is bound to the stamp and the address.
2. A **"deletion scheduled" email** is sent (en/ur), carrying that link.
3. The "email changed" notice to the old address carries a **7-day revert link**.
4. **2B is split into 2B1 and 2B2.**
5. The `free` plan is seeded with **no feature keys**; v1.1 adds them with its own migration.

**PRs and pushes** (each push after build, format, `dotnet test` and the script tests pass locally):

| PR | Branch | Pushes |
|---|---|---|
| 2B1 | `phase-2-backend-account` | 1. this plan · 2. migration `AccountAndEntitlements` + Google sign-in · 3. re-auth, `/v1/me`, password · 4. email change and revert · 5. entitlements, matrix, scrubbing |
| 2B2 | `phase-2-backend-deletion` | 1. the plan's status · 2. deletion and cancellation · 3. purge and retention · 4. matrix, scrubbing, docs |

**Google sign-in** (`POST /v1/auth/google {idToken, device, locale?}` → `TokenPair` with `isNewAccount`):
- **Keys**: `ConfigurationManager<OpenIdConnectConfiguration>` on Google's discovery document, through a
  named `HttpClient` (5 s timeout, no request logging or spans). It refreshes every 12 h.
  - An unknown `kid` forces one refresh (rate-limited by the library), then one retry; if the `kid` is
    still unknown → 401 `auth_social_token_invalid`.
  - If Google is unreachable, the last good keys are used. With none since start → 503
    `auth_provider_unavailable` with `Retry-After: 30`.
  - The 8.19.2 behaviour is checked in source before use.
- **Checks**:
  - Algorithm: only RS256 (so `none`, HS256 and HS256 with the public key as secret are rejected).
  - `iss`: `accounts.google.com` or `https://accounts.google.com`.
  - `aud`: `Google:WebClientId`.
  - `azp`: must be in `Google:AndroidClientIds` (a missing `azp` is rejected).
  - `exp`/`iat`/`nbf`: required, against the injected clock with 30 s of skew.
  - `sub`, plus a valid `email`.
  - `email_verified`: JSON `true` or the string `"true"`.
  - Every failure is 401 `auth_social_token_invalid`.
- **No nonce in v1**: the token is bound to our `aud` and `azp`, lives at most about an hour, travels
  only in a TLS body and is never logged. A nonce is the upgrade path (PLAN §10.2).
- **Config**: empty in `appsettings.json`, never fake values; blank, marked entries in
  `infra/.env.example`. While empty, the endpoint answers 503 `auth_provider_unavailable` and startup
  logs one warning. Staging and production require them (Phase 4). The real dev client IDs come before 2C.
- **Tests never call Google**: a test issuer with its own RSA keys behind a fake `HttpMessageHandler`
  serving the discovery document and the JWKS (rotation, down, fetch counting, every bad claim).
- **Linking** (a pure Domain decision, `GoogleLinking`), by Google's `sub` in `identity.user_logins`,
  never by email alone:

| Situation | Result |
|---|---|
| `sub` already linked | sign in to that account. The `sub` wins: an account whose email matches Google's isn't touched |
| linked account deactivated | 401 `auth_account_deactivated` |
| no link, no account with the email | create: verified, no password, `password_unconfirmed = false`, locale from the body (default `en`), the `user_logins` row, the default plan row; `isNewAccount = true`; no new-sign-in email for an account's first session |
| verified account, `password_unconfirmed = false`, no Google link | link and sign in; security email `google_linked` |
| account unverified, or `password_unconfirmed = true` | 409 `auth_link_requires_verification` plus the `google_link_reset` email (1 h reset link; 3/h per address, then 429) |
| account already linked to a different `sub` | 409 `auth_provider_conflict`; nothing sent |
| account deactivated | 401 `auth_account_deactivated` |

- **Races**: the email or login unique index retries the decision once; the session index retries as in
  login, then `409 auth_sign_in_conflict`.
- Google sign-in is in the sign-in rate class. `TokenPair` gains `isNewAccount` (false for login and
  refresh).

**Re-authentication** (`POST /v1/auth/reauth {purpose, password}` or `{purpose, googleIdToken}` →
`{reauthToken, expiresAt}`; ADR-0028):
- **Purposes**: `change_password`, `change_email`, `delete_account`; later phases add `delete_book` and
  `export`. The token works for its purpose only.
- **The `reauthToken`**:
  - An ES256 JWT from `JwtKeyRing`, header `typ: reauth+jwt`.
  - Claims: `iss`, `aud`, `sub`, `sid`, `purpose`, `jti`, `iat`, `nbf`, `exp` (+5 min), validated with
    no skew.
  - Bound to the caller's user and session.
  - **Single-use**: its `jti` goes into `identity.used_reauth_tokens` in the action's own transaction.
  - Sent only in the **`X-Reauth-Token`** header, read by an endpoint filter (never a URL).
- **Token confusion**:
  - A reauthToken as a bearer → 401 `auth_token_invalid`.
  - An access token in `X-Reauth-Token` → 403 `auth_reauth_required`.
  - Missing, expired, another session's or user's, wrong purpose, used or tampered → 403
    `auth_reauth_required`.
- **A wrong password** follows login's order (reads, hashing slot, the atomic claim on the account's
  email, PBKDF2 with nothing open, a short write). **The known-device exemption never applies to re-auth.**
  - `identity.sessions.reauth_failures` is raised atomically. At 5, the session ends with the new reason
    `reauth_failed` (a revocation) → 401 `auth_session_revoked`; below 5 → 401
    `auth_invalid_credentials`.
  - A success resets the column and the throttle row.
  - An account without a password: the dummy hash runs, it counts the same, and the answer is 401.
- **Google re-auth** needs the token's `sub` linked to the caller (otherwise 401 `auth_invalid_credentials`).
  It isn't counted toward the throttle or the column.

**Password, email and `password_unconfirmed`**:
- **`POST /v1/me/password {newPassword}`** (signed in, verified email, reauth `change_password`) → 204.
  - The registration policy (NFKC, 10–128 code points, the common list, HIBP failing open).
  - Hashing before the transaction. Then, in it: a new stamp; every other session ends (new reason
    `password_changed`); the `password_changed` email, or `password_added` when there was none.
  - The flag is **unchanged**.
- **`POST /v1/me/email {newEmail}`** (signed in, verified, reauth `change_email`) → always 202.
  - Rate limits: account emails, plus 3/h per new-address hash. The caller's own address → 400
    `email_unchanged`.
  - **New address free**: `identity.email_change_requests` (one per user, 24 h, replaced by a newer one)
    and `email_change_verify` to the new address. The outbox payload carries the request's ID, never the
    address. The token is bound to the stamp and the new address.
  - **New address taken**: `email_change_address_taken` to it, and no request row.
  - **Both cases**: `email_change_requested` to the current address, naming the new one ("if this wasn't
    you, reset your password now; that cancels the change").
- **`POST /v1/me/email/confirm {userId, token}`** (anonymous, website-called) → 204.
  - Under the account lock: checks, then the new address (verified), a new stamp, the request deleted,
    `identity.email_changes` recorded, and `email_changed` with the revert link to the **old** address.
  - The flag is cleared only when the request carries a valid access token for the same account.
  - A unique-index race → 409 `email_address_taken`. Other sessions aren't revoked.
- **`POST /v1/me/email/revert {userId, token}`** (7-day link bound to the stamp after the change and the
  old address) → 204.
  - Restores the old address, **removes the password and every Google link**, and ends every session
    (new reason `email_reverted`).
  - Rotates the stamp, and sends a password-reset link to the restored address.
  - Taken in the meantime → 409 `email_address_taken`.
- **`GET /v1/me`** → `{id, email, emailVerified, hasPassword, providers, locale, createdAt}`;
  **`PATCH /v1/me {locale}`** → 200 with the same body.
- **The flag by flow**:
  - Google sign-up: false. Google linking needs it false.
  - Google sign-in, re-auth, `PATCH /v1/me` and `/v1/me/password`: unchanged.
  - Email-change confirm: cleared only with the same account's access token.
  - Revert and the deletion cancel link: false.

**Deletion and purge** (2B2; F37, ADR-0020, ADR-0029):
- **`DELETE /v1/me`** (signed in and reauth `delete_account`; verification not required) → 202.
  - One transaction: `deactivated_at`; `purge_after = +30 days`; every session ended
    (`account_deactivated`), revoking every refresh token and erasing the kept copies; the pending
    email-change request deleted (the `email_changes` rows are kept: see "Notes for 2B2"); an audit event; the `account_deletion_scheduled` email with the "Keep my account" link.
  - The dispatcher sends that one type to a deactivated account (an explicit, tested exception).
- **A deactivated account elsewhere** (no enumeration):
  - Register, forgot and resend: 202 with no email. **Replaced by the 2B2 plan's item 7**: register and
    forgot resend `account_deletion_scheduled`.
  - Login: the right password → 401 `auth_account_deactivated`.
  - Google → 401 `auth_account_deactivated`.
  - Every email link → `token_invalid`, except the cancel link.
- **The daily purge** (03:30 UTC): batches of 50, `FOR UPDATE SKIP LOCKED`, one transaction per
  account, idempotent. It covers:
  - Audit events: `actor_id` and `target_id` pseudonymized with one new random UUID per account, no
    mapping kept.
  - The user's outbox rows (`payload->>'userId'`).
  - The `login_throttle` row for the email's HMAC.
  - `email_change_requests` and `email_changes`.
  - Then, by cascade: `used_reauth_tokens`, `user_plans`, refresh tokens, sessions, `user_logins`,
    `user_tokens` and `user_claims`, and finally the user.
  - Later phases plug in with `IAccountPurgeStep`.
  - An `account_purged` audit event against the pseudonym. Logs carry counts only.
- **Purge tests** (`FakeTimeProvider`):
  - the edge at +30 d (not before)
  - a re-run is a no-op
  - other users are untouched
  - two accounts get two pseudonyms
  - a scan of every `uuid` column finds no leftover ID
  - one account's failure rolls back only that account
- **Retention jobs** (daily):
  - audit events: 12 months
  - processed outbox rows: 7 days
  - refresh tokens: 30 days after expiry
  - expired email-change rows and `used_reauth_tokens`

**Entitlements** (2B1):
- **The new migration `AccountAndEntitlements`** (`IdentityAndOutbox` is never amended) adds:
  - the `entitlements` tables (PLAN §7), the `free` plan seeded as the default, and a `user_plans`
    backfill
  - `sessions.reauth_failures` and the new revoke reasons
  - `email_change_requests`, `email_changes`, `used_reauth_tokens`
- 2B2 adds its own migration for the purge indexes.
- A plan row is written with every new account (register, Google).
- `GET /v1/entitlements` → `{plan: "free", features: {}, quotas: {}}` with `Cache-Control: private,
  no-cache`; plan definitions are cached in memory for 5 minutes.

**Emails** (en/ur, in the CI "emails" artifact, Urdu listed below for review, in the approved style "ری
سیٹ کریں", "پاس ورڈ بنائیں"):
- 2B1:
  - `password_changed`, `password_added`
  - `email_change_verify` (`/confirm-email`)
  - `email_change_requested`, `email_change_address_taken`
  - `email_changed` (revert link → `/revert-email`)
  - `google_link_reset` (`/reset-password`), `google_linked`
- 2B2: `account_deletion_scheduled` (`/restore-account`).
- The three new website pages are added to 2F.

**Rate limits**:

| Endpoints | Class |
|---|---|
| `google`, `reauth` | sign-in |
| `me/email` | account emails |
| `me/email/confirm`, `me/email/revert`, `auth/account/restore` | email-link tokens (exempt from device headers) |
| everything else | signed-in |

**Errors**:
- 403 through a new `ForbiddenException` (`auth_reauth_required`, `auth_email_not_verified`).
- 503 through a new `ServiceUnavailableException` (`auth_provider_unavailable`).
- New codes: `auth_provider_unavailable`, `auth_provider_conflict`, `email_address_taken`; field code
  `email_unchanged`.
- Check order: 401 → 403 not verified → 403 reauth (checked, not consumed) → 400 body → the work, which
  consumes the `jti`.

**Authorization matrix**: the `Access` levels gain verified and reauth (with purpose), read from endpoint
metadata. Each 2B endpoint is tested for:
- anonymous
- another user (B's reauthToken with A's access token included)
- a revoked session
- a deactivated account
- unverified where required
- every bad reauthToken case, and a reauthToken used as a bearer

**Scrubbing**: `googleidtoken`, `reauthtoken` and `xreauthtoken` are added to `SensitiveData`. A whole
flow is asserted free of the ID token, the reauthToken, the email-change token, both addresses and the
header value in logs, traces and Sentry.

**Contracts**: `openapi.json` is regenerated, with mobile's DTOs in the same commit. No new shared vectors.

**ADRs**: ADR-0028 (re-auth tokens) and ADR-0029 (recovery links: email-change revert and deletion
cancel).

**Stop points**:
1. The owner opens the draft PR after this commit is pushed.
2. CI is read after each push.
3. Owner review at 2B1's CI green (including the Urdu in the emails artifact).
4. 2B2 after 2B1 merges.
5. Owner review at 2B2's CI green.

**Risks**:
- `azp`/`aud` from Credential Manager can't be proven without the real clients and a phone: checked in
  Google's documentation now, on the phone in 2C.
- The purge deleting the wrong data: one transaction per account, plus the other-user and `uuid`-scan
  tests.
- IdentityModel's refresh semantics: read in the source first.
- CI being the first to run the Docker tests: pushes per part.

### 2A close-out (branch `phase-2a-close-out`, 2026-12-07)

- **Email previews**: `EmailAndSecretsTests` used one `/verify-email` link for every email. Each email
  now gets the page it really links to (`/verify-email` for verify_email, `/reset-password` for
  password_reset_link and finish_sign_up, as `Outbox` builds them), so the "emails" artifact shows what
  users get. finish_sign_up's link is now checked too.
- **Platform name in new_sign_in**: the email shows "Android" or "iOS" instead of the raw `android` or
  `ios`, in both languages; the stored and API values are unchanged, and any other value is shown as it
  is (`EmailTemplates.PlatformName`). Tested for both names in both languages, plus a pass-through value;
  the four Android/iOS cases failed before the fix. `IdentityFlowTests` (Mailpit) now expects
  `(Android)`.
- **Urdu wording** (owner, `ur.json` only; English unchanged): "پاس ورڈ بنائیں" and "پاس ورڈ بنانے سے" in
  finish_sign_up, "جس پر یہ اکاؤنٹ استعمال ہوا ہے" for the signed-out devices, "جس سے پہلے کبھی سائن اِن
  نہیں ہوا" in new_sign_in, and "ری سیٹ کریں" / "ری سیٹ کیا گیا" in place of "دوبارہ ترتیب دیں" / "دوبارہ ترتیب
  دیا گیا" everywhere. "دوبارہ ترتیب" no longer appears in `ur.json`; no test checked the old text.
- **Checked locally**: build with warnings as errors; `dotnet format --verify-no-changes`; `dotnet test`
  651 tests, 597 passed and 54 skipped (the Testcontainers tests: no Docker here; CI runs them); the
  invisible-character check after `git add`; its tests (20 passed) and `ci_changes_test.sh` (18 passed).

### 2A resume notes, before the merge (kept for reference)

- **State on 2026-12-06**: **Phase 2 has started.** The plan below was approved by the owner on
  2026-12-06. PR 2A's branch `phase-2-backend-identity` exists (from `main` at `db4d58f`, with no
  upstream, so a bare `git push` can't reach `main`; push with `git push -u origin
  phase-2-backend-identity`). It holds only this docs commit so far.
- **2A's design is approved** (owner and reviewer, 2026-12-06, with ten changes; recorded in PLAN §3.3,
  §7, §10.2, §10.4, §15.3, §19 Phase 4, §21.2, and ADR-0012). The draft PR is opened by the owner.
- **2A's code is written and passes everything this PC can run** (2026-12-06): 574 backend tests, 534
  passed and 40 skipped (the Testcontainers tests: no Docker here); the Domain + Application coverage
  gate; architecture tests; `dotnet format`; the license gate; no vulnerable packages; the invisible-char
  check; both stacks' vector catalogs. Commits: domain rules (`52e9e22`), application handlers
  (`2b69ba8`), infrastructure and endpoints (`4999d7d`), then the integration tests and CI changes.
- **The owner's code review of 2A (`65e9373`) found 11 issues; all are fixed on the branch** (2026-12-06;
  section "2A code review fixes" below). Locally: 641 backend tests, 588 passed and 53 skipped (Docker),
  plus the coverage gate, architecture tests, format, licenses, vulnerabilities and the invisible-char check.
- **CI on PR #8 (`2f49928`) failed 4 checks; fixed** (2026-12-06; section "CI round 1 on PR #8" below).
  Locally after the fixes: backend 645 tests, 591 passed and 54 skipped (Docker); mobile format, analyze,
  493 tests, domain coverage 99.7%, tool tests; the invisible-character check over tracked and new files.
- The Data Protection test's assertion was fixed with the owner's approval (`84837e1`: `encryptedSecret`,
  `EncryptedXmlDecryptor`, `X509Data` with the test certificate's thumbprint, no `masterKey`).
- **CI round 3 (`84837e1`): 186 of 187 green**; the one failure was a flaky test, now fixed in the tests,
  and the "Compose logs" step no longer fails when compose never ran (section "CI round 3" below). The
  next run is the first to exercise those fixes in the Docker tests.
- **CI round 4 (`9feb32f`): only the migration bundle's image build failed** (the first `docker compose
  up` on this PR). Reproduced locally without Docker and fixed: Hangfire is now always registered, so the
  bundle build's OpenAPI generation passes service validation; `--verbose` stays on the bundle command
  (section "CI round 4" below). Locally after the fix: 645 backend tests, 591 passed and 54 skipped
  (Docker), format and the script tests.
- **Next step: CI on the draft PR.** It must show green, with these seen for the first time (the review's
  Testcontainers tests are in `ReviewFixFlowTests`):
  - the Testcontainers identity tests: `IdentityFlowTests`, `AuthorizationMatrixTests` (the
    signed-in and other-user cases), `JobsAndScrubbingTests` (Hangfire on PostgreSQL sending to Mailpit
    and the three recurring jobs; the migration over Phase 1's schema with data; no secret in logs,
    traces or Sentry across a whole flow). Their counts are in the run summary ("Integration tests")
  - the **"emails" artifact**: every email rendered in English and Urdu, for the owner to look at
  - the **CI timing of one password hash** at 210,000 iterations, in the run summary ("Password
    hashing"): to be copied here
  - `docker compose --profile api up` with the API's two secrets made in the job
  - the license gate with `license-overrides.json` (security workflow)
  Claude can't read CI yet (GitHub CLI not installed): the owner sends the result.
- Then 2A's stop point: the owner's review at CI green. No phone check in 2A.

### CI round 4 on PR #8 (`9feb32f`, 2026-12-06)

All 187 integration tests, the API image and Trivy passed, and the "Compose logs" guard worked. The
first-ever `docker compose up` on this PR failed building the migration bundle (Dockerfile target
`bundle`): "Build failed. Use --verbose to see errors."
- **Reproduced locally without Docker** with the Dockerfile's commands plus `--verbose` (output in the
  scratchpad, deleted afterwards). The first real errors:
  `error MSB3073: The command "dotnet …dotnet-getdocument.dll --assembly …Kitaab.Api.dll … --file-name
  openapi" exited with code 11.`, from
  `Error while validating the service descriptor 'ServiceType: Kitaab.Infrastructure.Email.IOutboxDispatchTrigger
  … ImplementationType: Kitaab.Infrastructure.Email.HangfireOutboxTrigger'` →
  `Unable to resolve service for type 'Hangfire.IBackgroundJobClient' while attempting to activate
  'Kitaab.Infrastructure.Email.HangfireOutboxTrigger'.`
- **Cause**: not a package or a resource. Building the bundle builds the API project, which generates
  `openapi.json` by starting the app in `dotnet-getdocument`. While the document is generated, 2A skipped
  `AddHangfire`, but `HangfireOutboxTrigger` (which needs Hangfire's `IBackgroundJobClient`) was still
  registered. `dotnet ef` runs that build with the Development environment, where ASP.NET Core validates
  every service registration at start (`ValidateOnBuild`), so it failed. A plain `dotnet build` generates
  the document as Production (no validation), which is why it passed everywhere else.
- **Fix** (`DependencyInjection.AddEmailAndJobs`): Hangfire's services are always registered (registering
  connects to nothing; the storage is built on first use); the job server and the recurring jobs still
  never start while the document is generated. The same bundle command now succeeds locally ("Done.
  Migrations Bundle: …").
- **`--verbose` stays in the Dockerfile's bundle command**, so a future failure shows its cause instead of
  "Use --verbose to see errors"; building a bundle needs no connection string or secret, so the log holds
  none.
- `docker compose up` itself (with the migrations and the API) runs for the first time on the next CI run.

### CI round 3 on PR #8 (`84837e1`, run 47667725574, 2026-12-06)

186 of 187 checks green. Two problems:
1. **A flaky test**: `IdentityFlowTests.Refresh_rotates_returns_the_same_successor_within_60_s…` failed at
   line 190 (`KeyNotFoundException`): the old token refreshed at exactly +60 s got 401 instead of the same
   successor. **Cause, confirmed in Npgsql's source** (`src/Npgsql/Internal/Converters/Temporal/PgTimestamp.cs`
   on `main`: `return (value.Ticks - PostgresTimestampOffsetTicks) / 10;`, under the comment "we just drop
   the additional precision"; `DateTime` and `DateTimeOffset` both use it; the docs give only "1
   microsecond" precision): Npgsql **truncates** the 100-ns digit when writing timestamptz. `IdentityHost`
   started its `FakeTimeProvider` at the system time, with a sub-microsecond fraction, so `consumed_at`
   read back slightly earlier than written; at exactly +60 s the gap was 60 s plus that fraction,
   `RefreshRotation`'s "≤ 60 s" failed, and the server rightly saw reuse. It passed only when the start
   landed on a whole microsecond. **Fix, in the tests** (production's error is under 1 µs; the rule isn't
   loosened): `IdentityHost` starts its clock on a whole second, so every stored time round-trips exactly.
   It's the only fixture that builds a fake clock from the system time. Also: the outbox-retry test moved
   rows with the wall clock while the dispatcher compares with the host's clock; it now uses the host's.
   **Time-edge assertions after a database round trip**, now deterministic: the +60 s grace and the +61 s
   reuse (`Refresh_rotates…`, `Two_parallel_refreshes…`); the login delay's `Retry-After: 2`
   (`The_delay_answers_429…`); the claims at the wait's edge, including the stranger's 5 claims then 429
   (`Ten_parallel…from_a_stranger…`) and the per-count edges and the 24-hour stale row in
   `The_claims_SQL_agrees…` (a fixed whole-second time already). The 90-day and 365-day limits and the
   email-link expiry edges are tested only without a database (domain and application unit tests), and
   stay exact there.
2. **A noisy step**: "Compose logs" (`if: failure()`) failed with "required variable EMAIL_HASH_KEY is missing
   a value": the tests failed before the compose step created `infra/.env`. Without that file the step now
   prints "compose never started" and succeeds; otherwise it prints the logs as before. The file is never
   printed.

### CI round 1 on PR #8 (`2f49928`, 2026-12-06)

Four checks failed. Causes, each confirmed before changing anything, and fixes:
1. **security / Trojan Source**: a raw U+202E in `ReviewFixPipelineTests.cs`. It passed locally because the
   check listed only tracked files, and the file was new. Now the escape `‮` (written with a byte
   trick: the editing tools and a perl `\u` both turned the escape back into something else, which
   `641504c` shows). `check_invisible_chars.pl` now lists tracked files and untracked ones that aren't
   ignored; its tests have an untracked-file case and an ignored-file case (20 pass).
2. **Mobile / generated code**: `contracts/openapi.json` gained 10 DTOs in 2A without regenerating
   `mobile/lib/core/api/generated`. Regenerated with mobile.yml's exact commands (only swagger_parser's
   output changed). CLAUDE.md's Definition of Done now says every `openapi.json` change regenerates the
   DTOs in the same commit.
3. **Backend integration tests (22 of 183)**:
   - a) **Real bug**, reproduced locally without Docker: Microsoft.IdentityModel's default
     `CryptoProviderFactory` caches signature providers process-wide by key, so a second host's key ring
     (same test key) signed and validated with a provider wrapping the first ring's disposed ECDsa. The key
     ring now owns a factory with caching off, used for signing and validation (`JwtKeyRingTests`, and a
     two-host test on PostgreSQL).
   - b) The image test's container (Production) had no Data Protection certificate, nor the other 2A
     settings: it now gets this run's secrets. `infra/make-local-secrets.sh` makes the compose secrets,
     the certificate included, and compose requires all of them. **The test hosts did have their
     certificate**: shown without Docker (`DataProtectionTests`: the stored XML holds `encryptedSecret`,
     `EncryptedXmlDecryptor` and `X509Data`, no `masterKey`). The failing Docker test asserts
     `CertificateXmlEncryptor`, which never appears in that XML: the assertion is wrong. Not changed yet:
     the owner asked to be told first.
   - c) EF read the JSON literal's braces as placeholders: now a parameter.
   - d) The new-sign-in text since item 5, and the revert-and-reapply test now expects every mapped table.
   - e) The existing-vs-unknown test registered its "unknown" address first: now a fresh address per step,
     and the never-registered ones get no email.
   - f) Row order under the frozen clock: refresh rows by token hash; elsewhere the laptop session by its
     token's `sid` (the old `Single` also matched two sessions), sessions compared unordered, audit events
     by their identity column.
   - g) The 401 in `Sign_up_verify_and_sign_in…` (validation with the disposed key) and the
     `KeyNotFoundException` in `Refresh_rotates…` (a 500 body has no `refreshToken`) both came from (a).
     Mailpit's header names are now looked up case-insensitively.

### 2A code review fixes (owner's review of `65e9373`, 2026-12-06)

| # | Issue | Fix | Tests |
|---|---|---|---|
| 1 | Pre-account takeover: registering an address with an unverified account sent a verify link | That case sends **finish_sign_up** (English and Urdu) with a reset link (1 h); the reset handler sets the password, verifies the address, clears `password_unconfirmed`, ends every session. Same 202 and timing; new accounts and `/email/resend` keep the verify link | `ReviewFixTests`, `ReviewFixFlowTests.An_attacker_who_registers_first…` |
| 2 | Login-delay race: unlocked read, absolute write | One atomic claim (upsert with the wait in its `WHERE`, `RETURNING`) before the password check; no row → 429; a correct password deletes the row; the hashing slot is taken first | `Ten_parallel…` (both), `The_claims_SQL_agrees_with_the_Domain_delay…` |
| 3 | A transaction held during PBKDF2 | Login and reset: reads, slot, claim, hash with nothing open, short write transaction; reset re-checks the link under `FOR UPDATE` | the unit fake fails on an open transaction; `Hashing_never_runs_with_a_transaction_or_connection_open…` on the real DbContext |
| 4 | No per-IP refresh ceiling | `RateLimits:RefreshPerIpPerMinute` (120) as an endpoint filter after the per-device policy | `A_new_device_id_on_every_refresh…` |
| 5 | Disguising device names | Cf, line/paragraph separators, controls and unassigned code points refused (`device_name_invalid`); new_sign_in says `Device name: “…”` in both languages | `ReviewFixPipelineTests` (each code point), template tests |
| 6 | Concurrency edges | a) a unique violation on the one-session index retries once, then `409 auth_sign_in_conflict`; b) one on the email index means "already has an account" (202); c) the link check locks the user row (`FOR UPDATE`, then reloads the row) | unit tests for each; `A_double_tap…`, `Two_registrations…`, `The_same_reset_link_used_twice…` |
| 7 | Refresh expiry past the session | `expires_at = min(now + 90 d, session start + 365 d)` on sign-in and rotation | `Sessions` theory at the edge; the 80-day refresh walk |
| 8 | Missing parallel-refresh test | Two parallel refreshes return the same successor; the old token after 60 s revokes | `Two_parallel_refreshes…` |
| 9 | IPv6 in per-IP limits | `ClientAddress.KeyOf`: IPv4 by address (mapped IPv6 as IPv4), IPv6 by /64, for every per-IP limit | `Per_address_limits_key…` |
| 10 | Verifying with the attacker's password still live | `identity.users.password_unconfirmed`: true at registration; cleared by a password set through an emailed link, or by a verify carrying a valid access token for the same account; a bad token on verify is ignored, never a 401. PLAN §10.2 has the 2B Google rule | `ReviewFixTests` (four cases), the three verify flows in `ReviewFixFlowTests` |
| 11 | The kept successor copy outlived its use | Rotating a token erases its predecessor's copy in the same transaction; the minutely job stays for successors never used | `Using_the_successor_erases…` (unit) and `The_predecessors_kept_copy…` |

- **The migration was amended, not added to**: `IdentityAndOutbox` was regenerated with
  `password_unconfirmed`, because it isn't on `main` or deployed anywhere and CI's databases are thrown
  away after each run, so 2A keeps one migration.
- **Item 2's test expectation, changed and explained**: with the claim, 10 truly parallel wrong guesses
  from a stranger are claimed only until the wait starts (5 count; the other 5 get 429), so "failures =
  10" and "429 during a wait" can't both hold for one burst. The tests check both properties
  separately: 10 parallel guesses from the user's known device (which skips the wait) leave exactly
  `failures = 10`, and the stranger's burst counts exactly 5 with 5 × 429.
- **The commits aren't one per item**: items 1, 2, 3, 6, 7, 10 and 11 change the same ports and handlers
  (`Ports.cs`, `Login.cs`, `Register.cs`, `PasswordReset.cs`, the EF stores), so splitting them would have
  left commits that don't build. The source changes are one commit, then unit tests, integration tests and
  docs.
- **For 2C**: (a) the app strips format characters (Cf, including ZWJ U+200D and ZWNJ U+200C, which
  family emoji and some Urdu names use) and separators from the device name before sending, so a
  phone named with them still signs in; (b) the password field normalizes with NFKC and counts code
  points (PLAN §10.2); (c) the app opens verify links while signed in, so the password is confirmed.
- **Not built, offered to the owner**: an account that is verified but still `password_unconfirmed`
  (verified from the website) gets "already registered" on a new registration, which points to Forgot
  password and fixes it. Sending finish_sign_up there too would be a small improvement; not done without
  the owner's OK.

### 2A design review (owner and reviewer, 2026-12-06)

**Approved as proposed**: the 365-day absolute session; email-link lifetimes (verify 24 h, email change
24 h, reset 1 h); 10/min per IP for the email-link token endpoints; `ProtectKeysWithCertificate` for the
Data Protection keys; the `Identity:EmailHashKey` secret; the grace copy erased within about 2 minutes
while the grace stays exactly 60 s; the ~1 ms outbox timing difference on resend and forgot.

**Changes asked for, and where each is**:
1. `/v1/config` and the health endpoints never require `X-Device-Id` (accepted when present); the 426 rule
   still applies (PLAN §10.4). The same exemption covers `email/verify` and `password/reset`, which the
   website's pages call from a browser (found while designing; PLAN §10.4).
2. Passwords are NFKC-normalized before the length, common-list and HIBP checks and hashing; length in
   code points; no trimming; tests with Urdu, emoji, composed vs decomposed, and U+FDFA (PLAN §10.2;
   **2C: the app's password field uses the same rule**).
3. A device with an active or normally ended session for the account skips the login delay, still
   counting against the per-IP limit; revoked sessions (sessions list, refresh reuse, password reset,
   deactivation) don't count (PLAN §7 `revoke_reason`, §10.2). Each case tested.
4. ADR-0012 clarifications: the same successor only while it's unused; the copy erased within ~2 minutes.
5. One email normalization for the lookup, the throttle hash and the per-email limit, with a test.
6. Emails in 2A: verification, "already registered", the password-reset link, and the security emails
   "new sign-in" and "your password was reset", each in English and Urdu and checked in Mailpit in CI.
   2B: "password changed", the email-change notices, and the Google-link reset email.
7. `admin generate-signing-key` and `admin generate-dp-certificate` write straight into user secrets and
   print only the key ID or the certificate thumbprint. Secrets never appear in the chat.
8. One hash at 210,000 iterations is measured in CI and recorded here (CI's CPU isn't staging's; staging
   re-measures in Phase 4). Every hash goes through a small concurrency limit; when full, a short wait,
   then `429` with `Retry-After`; the dummy hash too. Tested.
9. A 429 metric per rate-limit class (label: the class only); Phase 4 reviews the per-IP limits against
   real staging traffic (carrier-grade NAT).
10. The common-password list's source and license are under "Dependencies added".

**Checks done before the code** (§21.2 and the APIs 2A depends on, 2026-12-06):
- HIBP and Postmark: PLAN §21.2.
- **Hangfire's recurring jobs are minute-based** (docs: "checks the recurring jobs on a minute-based
  interval"; `Cron` builds 5-field expressions only). So the outbox can't be swept every 30 s: each
  outbox row enqueues a dispatch job after its transaction commits, and a recurring sweep runs every
  minute (PLAN §3.3). Hangfire.PostgreSql 1.21.1 (LGPL-3.0 on NuGet): `UsePostgreSqlStorage(c =>
  c.UseNpgsqlConnection(...), options)`, `SchemaName` default `hangfire`, `PrepareSchemaIfNecessary`
  default true, `QueuePollInterval` default 15 s.
- **Identity's `PasswordHasher` in .NET 10** (source, release/10.0): V3 is PBKDF2-HMAC-SHA512, 16-byte
  salt, 32-byte subkey, default 100,000 iterations; a stored hash with fewer iterations than configured
  verifies as `SuccessRehashNeeded`; subkeys are compared with `CryptographicOperations.FixedTimeEquals`;
  the `user` argument isn't used.
- **Mailpit**: SMTP on 1025 and the API on 8025, no authentication by default; `GET /api/v1/messages`,
  `GET /api/v1/message/{id}`, `GET /api/v1/message/{id}/headers`, `DELETE /api/v1/messages`. The JSON
  field names are read from the running container in the first CI run, not assumed.
- **SecLists** is MIT; `Passwords/Common-Credentials/100k-most-used-passwords-NCSC.txt` exists on
  `master`.

### Phase 2 plan (approved by the owner on 2026-12-06)

Six pull requests, one at a time. Each branch is created from `main` after the previous PR merges,
and each PR is mergeable on its own with CI green. The full plan, with tasks, files, tests, risks and
stop points per PR, was presented in plan mode; the summary:

| PR | Branch | Delivers | Owner input before it starts |
|---|---|---|---|
| 2A | `phase-2-backend-identity` | Hangfire and the outbox; email/password auth; ES256 tokens; refresh rotation and grace; sessions; rate limits and progressive delays; security emails (en/ur, checked in Mailpit in CI); the 426 check; `X-Device-Id`; `DomainRuleException` → 4xx; the 2 MB body test on Kestrel | none |
| 2B | `phase-2-backend-account` | Google sign-in (server), re-auth, `/v1/me`, password and email changes, entitlements, account deletion and the 30-day purge, the full authorization matrix. **Split by the owner on 2026-12-07** into 2B1 (`phase-2-backend-account`) and 2B2 (`phase-2-backend-deletion`); see "2B plan" | none |
| 2C | `phase-2-app-auth` | App sign-in and sign-up, tokens and refresh, sessions, account settings, Google sign-in, sign-out and deactivation, the database error screen's recovery (PLAN §19 Phase 2 item 14) | Google web and Android dev clients for the placeholder `com.example.kitaab.dev` (changed 2026-12-12: the domain, app name and real app ID move to before Phase 3's first Play upload, ADR-0016 amendment; PostgreSQL and Mailpit run in docker compose with SeaweedFS, not natively, PLAN §20) |
| 2D | `phase-2-app-onboarding` | Onboarding steps 1–4 and 7, guest mode, local user settings and consent, the one `MoneyFormatOptions` provider, entitlements cache, maintenance and notice overlays, the consent-gated PostHog client with `forced_update_shown` | PostHog EU project key |
| 2E | `phase-2-app-lock` | PIN, biometrics, timeout, switcher hiding, screenshot blocking, ADR-0024 and the Forgot-PIN branches | none |
| 2F | `phase-2-release-and-website` | `--obfuscate` and `--split-debug-info` with Sentry symbol upload; the website built and checked in CI | Sentry DSN; `SENTRY_AUTH_TOKEN` Actions secret |

**Owner's answers to the plan's questions** (2026-12-06):
1. Onboarding steps 5–6 move to Phases 3 and 5 (PLAN §19 updated in each phase, with the reason).
2. On the database error screen, the full resync moves to Phase 3 and "Restore from a backup file" to
   Phase 6; 2C builds the key-record rebuild, the set-aside data manager and "Sign in to restore".
3. Forgot PIN's guest restore moves to Phase 6, and "sync first when online" before an erase to Phase 3.
4. The owner installs **PostgreSQL and Mailpit natively** (no Docker) before 2C. Claude gives the exact
   versions and steps when 2C starts, including what the API needs for object storage locally. The
   forced update against a real API is checked on the phone then.
5. The owner installs **GitHub CLI**, signed in with a fine-grained token with an expiry date that can
   only read this repository (contents, actions, pull requests, commit statuses). Git keeps its
   credential manager for pushing. **Claude uses `gh` only to read CI results and logs**: never to
   create, approve or merge PRs, re-run workflows or change settings unless the owner asks. Until
   it's installed, Claude asks the owner for each CI result and never assumes a run passed.
6. The website is built in 2F and **deployed in Phase 4** with the staging hosting; App Links
   verification on the phone moves with it.
7. The staging Google OAuth client moves to Phase 4.
8. `identity.login_throttle`, keyed by the normalized email's HMAC, is added (PLAN §7).
The domain and app name come before 2C; until then the placeholder app ID stays. **Changed** (owner, 2026-12-12; ADR-0016 amendment): they come before Phase 3's first Play upload, a hard deadline; 2C keeps the placeholder.

**Pushing** (owner, 2026-12-06): Claude pushes each Phase 2 branch and says so; the owner opens it as a
draft pull request, after which every push runs CI. Claude may push work in progress for CI. Never push
to `main`, never force-push, never merge: the owner opens, marks ready and merges the PRs.

### Phase 1 close-out (2026-12-06)

- **Phase 1 is closed.** `main` is at `db4d58f` (PR #7, the close-out, squashed).
- **The skip path is verified on GitHub**: PR #7 changed only docs, so its CI run skipped Backend and
  Mobile, and "CI result" still passed (owner, 2026-12-06).
- **Before (2026-12-06)**: **Phase 1 and its review fixes are merged.** PR #3 went into `main`
  as `cacd818` (then Dependabot #5 and #4); the review fixes went in through **PR #6** as the merge
  commit **`eb54c6e`** (2026-12-06; parents `450ed31` and `7a1f26a`, the bot's commit with the 40
  new golden images). CI #3 and security #21 passed on `eb54c6e`. `main` is protected by the ruleset
  **"protect-main"**: pull requests only, no force push or deletion, and **"CI result" plus the 4
  security checks** required. The `phase-1-review-fixes` branch is deleted, locally and on GitHub.
  (CI #1, an old pull-request run on `82c5fe7` from before the images existed, was re-run by mistake
  and failed again; it means nothing.)
- The next step then, the Phase 2 plan in plan mode, is done (approved 2026-12-06, above). The items
  marked "Phase 2" under "Later" below are placed in it (2A: `DomainRuleException`; 2C: the set-aside
  key entries, the key-record rebuild, restore and resync on the error screen; 2F: `--obfuscate`).

### Phase 1 review fixes (branch `phase-1-review-fixes`, 2026-12-05)

1. **Start fresh never destroys a key** (`95164ac`, ADR-0002 amended). Every new key goes under a new
   entry (`db.key.<stamp>.<hex>`), checked absent and read back; no entry is overwritten or deleted.
   The key record `files/db/database-keys.json` (entry names only, written atomically) links each file,
   including set-aside ones, to its key entry. Installs without a record open unchanged with
   `db.key.v1` and write nothing. Start fresh records a pending set-aside before moving files, and every
   open finishes it, so a kill between any two steps loses nothing (tested after every step). Open
   failures are classified by SQLite result code: `keyMismatch` (NOTADB), a new `temporary` (BUSY,
   LOCKED, IOERR, CANTOPEN, FULL, file-system errors), `fileDamaged` (CORRUPT, an unencrypted file, a
   damaged record), `unexpected`. `db.unreadable_file` is no longer written.
2. **Every startup failure reaches a screen** (`191902d`). `startApp(StartupServices)` replaces the
   sequence in `main()`; every part can be injected. Any error before the first frame becomes a
   `StartupFailure` with a stable code (`database_unavailable:<reason>[:<detail>]` or
   `startup_failed:<stage>:<type>[:<code>]`), is reported, and shows the error screen; a database
   opened before a later failure is closed. When start fresh is offered: after 2 failed retries for
   the key reasons, after 3 for `temporary`, at once for `fileDamaged`, never for a full disk, an
   unexpected error or a failure outside the data (changed in the second review, below).
3. **No exception messages on the server** (`28c1ed5`). Serilog console, OTLP and test sinks sit behind
   `ExceptionScrubbingSink` (`exception.type` and `exception.stacktrace` instead of the exception);
   Sentry drops exception values, mechanism descriptions and data, message params, and breadcrumb text
   (`SentrySetup`, `SentryEventScrubber`); traces blank `exception.message` through an
   `ExceptionRecorder` listener (Npgsql calls `Activity.AddException`), keep `RecordException` off,
   and drop Error status descriptions. Types and stack traces stay, for inner and aggregate exceptions
   (`ExceptionText`).
4. **`/v1/config` resilience** (`9cb2978`). `RemoteConfigCache` keeps a 30 s cache and the last good
   snapshot; a failure is cached for 30 s too (one query and one error log per period, naming the
   row's key). With no good snapshot since start: 503 `config_unavailable`, `no-store`,
   `Retry-After: 30`. `Cache-Control: private, max-age=3600` (owner-approved; PLAN §10.3 and §10.5).
5. **Small fixes**: a client disconnect is 499 at Information, never a 500 or a Sentry event; a
   server-caused cancellation stays a 500 (`489379c`; .NET 10's exception middleware already did this,
   and the handler keeps the rule as a guard). The oasdiff entry is removed; Dependabot titles PRs
   `build(deps): …` (`248fc12`). CI is one `ci.yml` with "Changed areas", "Backend", "Mobile" and
   "CI result" (`5ca349b`).

**Second review** (owner and reviewer, 2026-12-05), one commit each, every new test red first:
1. **Exception text through log template arguments** (`dcdeace`). EF Core logs SaveChangesFailed and
   QueryIterationFailed with the exception also as a template argument. **Finding**: Serilog has
   already turned that argument into its `ToString()` (a string property) before any enricher or sink
   runs, and it has no public capture policy that applies without `@` (`AsScalar` matches exact types;
   destructuring policies apply only to `@` properties). So `ExceptionArgumentScrubbingLoggerFactory`
   wraps the logger factory `AddSerilog` registers and describes every exception argument (also in a
   collection, and in scopes) before Serilog captures it: general, not only EF. `ConfigureLogger` now
   reads only `Serilog:MinimumLevel` from configuration, so a sink in `Serilog:WriteTo` (settings or an
   environment variable) can't bypass the wrapper. **Sentry's logger provider receives no log events**
   (Serilog owns the factory, `writeToProviders` off); a test pins it, with the transport shown working.
2. **When start fresh is offered** (`b4213bc`): never for `unexpected` (Retry, with "update the app from
   the Play Store, then try again") or a full disk (new reason `diskFull`: `SQLITE_FULL`, or no space
   left, errno 28 / Windows 112 and 39; "free up some space, then try again"). The other thresholds
   stay. ADR-0002 updated.
3. **`ci.yml` concurrency** (`395e1e1`): pull requests cancel their older runs; every other run has a
   group per commit SHA and never cancels. Not testable here (GitHub behaviour).
4. **Start-fresh text** (`4850760`): says only what's true after every reason: the data stays on this
   phone, set aside and not deleted; uninstalling or clearing storage deletes it.
5. **Small fixes** (`3f2502c`): `ci_changes.sh` uses `--no-renames` (a file moved out of an area runs
   that area; tested); this branch's dates corrected to 2026-12-05.

**Decisions confirmed with the plan** (owner, 2026-12-05): an interrupted start fresh is finished on
the next start, not rolled back; failures outside the data offer Try again only; `/v1/config` answers
503 rather than default values when it has no good config; `db.unreadable_file` is removed; key entries
left unused by an interrupted run are kept.

**Check names that changed** (the workflow "backend" and "mobile" runs are now jobs of "CI"):

| Before | Now |
|---|---|
| Build, test, image and compose | Backend / Build, test, image and compose |
| OpenAPI breaking changes | Backend / OpenAPI breaking changes |
| Format, analyze, generated code, tests and coverage | Mobile / Format, analyze, generated code, tests and coverage |
| Android build, ABIs, required features, minSdk and 16 KB alignment | Mobile / Android build, ABIs, required features, minSdk and 16 KB alignment |
| Goldens (Linux only) | Mobile / Goldens (Linux only) |
| (new) | Changed areas · CI result |

The 4 `security` checks keep their names. Older notes below use the old names.

**Verified locally** (2026-12-05, after the second review): backend `dotnet build` (warnings as
errors), `dotnet format --verify-no-changes`, `dotnet test` (366 tests: 350 passed, 16 skipped because
they need Docker), the coverage gate (Domain and Application ≥ 90%), licenses, no vulnerable packages;
mobile `dart format`, `flutter analyze`, the code generation with no diff left, `flutter test
--exclude-tags golden` (493 passed), the Dart domain coverage gate (99.7%), the golden dry run (168);
`check_invisible_chars.pl` and its 18 tests; `ci_changes_test.sh` (18 cases); the workflow YAML parses.
No dependency changed. Not verified here: see
"Unverified items" (Docker tests, `docker compose up`, goldens, the CI workflow on GitHub, start fresh
on a phone).

**Later** (recorded for the phases that need them):
- **Phase 4, the production connection strings** (recorded only; owner, 2026-12-16): the "Cannot load library
  libgssapi_krb5.so.2" line at the API's start is harmless. Npgsql 10 tries Kerberos encryption first by default
  (`GSS Encryption Mode=Prefer`), the chiseled image has no Kerberos library, and it goes on with TLS or the
  password; once per process. `GSS Encryption Mode=Disable` in the connection string would remove it (untested).
- Map `DomainRuleException` to a 4xx when the first endpoint needs it.
- When the deploy spec is written: App Platform's health check uses `/health/live`; uptime checks keep
  `/health/ready`.
- Validate `remote_config` on write in the Phase 7 admin CLI.
- ~~Phase 2's restore or discard of a set-aside database, deleting its key entry too~~: **done in 2C push 6**
  (ADR-0002, "Recovery on the device").
- ~~**Phase 2**: a damaged key record rebuilt from the stored `db.key.*` entries~~: **done in 2C push 6**.
- **Phase 2**: with Retry only for `unexpected`, a user whose problem an update doesn't fix stays on the
  error screen (data untouched) until restore arrives. **2C push 6** makes "Sign in to restore" and the
  set-aside data reachable from that screen; **the resync is Phase 3** (until then the account brings no
  books back).
- When `--obfuscate` arrives (Phase 2, carried forward below): the `unexpected` startup codes end in the
  error's runtime type, which obfuscation turns into a short meaningless name. The expected types
  (platform, file system, format, SQLite) are mapped explicitly and stay readable; decide then whether
  to map more.

### Phase 1 resume notes, before the merge (kept for reference)

- **State then**: **Phase 1 (Foundations) was in progress** on branch `phase-1-foundations`.
  Steps 1–8 were merged into `main` through PR #1 with CI green (2026-12-02), and the branch was then
  brought level with `main`. Part B (Flutter) continues on the same branch, in **PR #3** into `main`
  (opened at push point 2; Dependabot took #2). Don't merge it: Phase 1 merges only when it's complete
  and CI is green. Phase 0 is approved and on `main`.
- **Push point 2 is done** (2026-12-05): PR #3 has all 9 checks green on `9e54cbe` (the bot's golden
  commit after the owner's last push), and the owner pulled it. PR #3 stays open, not merged, until
  Phase 1 is done.
- **Stop point 2 is in progress** (2026-12-05). The owner installed Android Studio and tests on their
  own phone over USB debugging. **Owner decision: no emulators for now** (ADR-0026 amendment): the
  API 24 and 1–2 GB RAM checks moved to "Unverified items", to be done before release on a borrowed
  old phone or on emulators then. Steps 15–18 run on the phone only. Setup checked and completed
  (see "Development machine"). No Docker on this PC yet, and `config/dev.json` points at 10.0.2.2
  (emulator only), so steps that need the API use `adb reverse` or are listed as unverified.
- **Steps 15–17 are done on the phone** (2026-12-05): the release build runs (arm64 and 32-bit), the
  encrypted-DB spike is final (ADR-0002), and the font benchmark keeps Nastaliq (ADR-0015).
  **Step 18 is blocked**: the first memory measurement is over the PLAN §3.4 budget (Home 182 MB PSS
  on the profile build the script measures, about 113 MB on the release build, against 110 MB).
  ADR-0026 says to stop and ask; the numbers and the questions are under "First memory measurement"
  below.
- **The pushed commits passed CI** (2026-12-05): the owner pushed up to `b2175c3`, re-added the
  `update-goldens` label, and CI was all green after the bot's golden commit `fba4a91`, which the
  owner pulled.
- **Owner's answers (2026-12-05)**: (1) Home is measured on the release build after Android compiles
  it; collect evidence first (720p and 1080p breakdowns, the items we control), then propose the
  budgets in an ADR draft, and don't change PLAN §3.4 until approved. **Done: ADR-0027 (Proposed)**,
  with the evidence. (2) SPEC §15 and ADR-0016 stay; the Redmi Note 11 is the **development phone**,
  its numbers optimistic, and a 2–4 GB phone stays on the before-release list. (3) Platform 35 and
  CMake 3.22.1 may stay. (4) `stay_on_while_plugged_in`: Claude never changed it (MIUI refused the
  write); it reads 0. (5) The `.gitignore` `.fake` line isn't the owner's: it comes from the Ionide
  F# extension (see the log); not committed.
- **ADR-0027 accepted** (owner, 2026-12-05, with changes: MiB, an estimated release-build scenario peak,
  the Dart heap measured, two carried-forward items). PLAN §3.4, `memory_check.ps1` and the in-app
  alarm updated; re-measured within the budget and the alarms. **Step 18 is done**, and the Phase 1
  acceptance review is below. `.gitignore` restored to its committed version (the owner uninstalled
  Ionide).
- **Next action: push point 3.** The owner pushes the commits after `fba4a91`; CI must go green (no
  golden changes expected). Then the owner decides on merging PR #3 from the acceptance review below.
  The owner can turn MIUI's "USB debugging (Security settings)" off; it's needed again only for the
  next `memory_check.ps1` run (720 × 1600).

**History of push point 2** (kept for reference): steps 9–14 were pushed and PR #3 opened (2026-12-04). First CI
  results: `mobile` / checks, `security` and the backend build green; `mobile` / Android failed on `resValue` under AGP 9
  (and, on an earlier run, Maven Central's HTTP 429); oasdiff reported one deliberate breaking change;
  `goldens` failed only because no images existed. The owner added the `update-goldens` label, the
  bot committed the 128 images (`da4e9ae`), and the owner pulled them. GitHub held the runs the bot's
  push started as "Action required" until the owner approved them.
- **Second CI round** (after the owner pushed `ff29d13`): 8 of 9 checks green. The Android build
  works: the dev release APK (67.6 MB) and AAB (65.5 MB) built, and `check_apk_abis` passed for all
  three ABIs with 6 libraries each. Goldens passed against the bot's images, and oasdiff passed with
  the ignore file. The one failure was `check_manifest_reach.sh`: real aapt2 prints
  `minSdkVersion:'24'`, not `sdkVersion:'24'`.
- Then the owner pushed the commits after `ff29d13`: the badging fix
  (`92fd763`); the golden findings, no DEBUG banner (`b13dea2`), AmountText's icon (`dc72672`, then
  `0d92425`) and TransactionRow's amount (`ca960bb`, then `0c2a37a`); the amount-layout round
  (shared real-font loading `7610717`, StatTile tests `b8e8e53`, the gallery's StatTiles `3f86c47`,
  the 40% rule `598f163`); the decimals default (`b4afec9`, gallery samples `76f5a2d`); and the
  PROGRESS updates. They changed what goldens show, so the steps were:
  1. The owner removes and re-adds the `update-goldens` label. When the bot commits, approve its
     waiting runs and pull. Images that change: the four screen goldens (banner gone); every amount
     sample without paisa (the PKR default), plus a new AmountText sample with paisa on
     (Rs 1,250.75); the kind icon at the font size (16 px at 1×); TransactionRow (in the 400 px
     golden window both rows stay beside the title at 1× and move to their own line at 2×);
     StatTile (side by side at 1×, one per row at 2×). Look at them before going on.
  2. Wait for `backend`, `security` and `mobile` on PR #3. The manifest step now prints the whole
     badging output if it fails again.
  3. Claude fixes what CI finds. To make new images after a change that affects them, remove the
     `update-goldens` label and add it again; if the bot's push is rejected because the branch moved,
     add it again. After the bot commits, approve its waiting runs in the Actions tab (closing and
     reopening the PR, or pushing the next commit, also works).
  4. With CI green, Phase 1 continues at **STOP: Android Studio** (stop point 2). Done: the bot
     committed `9e54cbe` and all 9 checks passed on it.
- **After PR #3 merges**, delete the entry in `contracts/oasdiff-err-ignore.txt`: done on
  `phase-1-review-fixes` (`248fc12`).

### Phase 1 acceptance review (PLAN §19, 2026-12-05), for the decision on merging PR #3

Each criterion is **done**, **done with a note**, or **moved to the before-release list** (with the
reason). "CI" means GitHub Actions on PR #3, all 9 checks green on `fba4a91`; the commits after it
(the ADR-0027 work) are checked at push point 3.

| # | Criterion | Status |
|---|---|---|
| 1 | `docker compose up` starts PostgreSQL 18, the S3 store and Mailpit, all healthy; `.env.example` documents every variable | **Done with a note**: verified in CI (`backend.yml` waits for `/health/ready`, checks that postgres, seaweedfs and mailpit report `healthy`, and reads `/v1/config`). Not run on this PC: Docker isn't installed (owner, 2026-12-02); when it is, run it locally once. `.env.example` done in step 6 |
| 2 | Actions (backend, mobile, security) green on the pushed branch, with every listed check | **Done**: all 9 checks green on `fba4a91`, covering warnings as errors, both format checks, analyze, all tests and the coverage gates (.NET ≥ 90% Domain and Application; Dart ≥ 90% `lib/core`), the license gates, vulnerable packages, OSV-Scanner, gitleaks, the D17 code-generation check, 16 KB alignment, and the ABI, required-feature and minSdk checks on the APK and AAB. The later commits still need their run (push point 3) |
| 3 | Backend skeleton (modules and architecture tests, ProblemDetails with `code` and `correlationId`, Serilog JSON with the denylist test, OpenTelemetry off by default, health endpoints, options fail fast, the NFKC self-test in the `-extra` image, `GET /v1/config` with an ETag, `openapi.json` on build, Scalar in Development only) | **Done** (steps 3–5, 7–8): `ScrubbingTests`, `StartupTests`, the image test in CI; Scalar is mapped only when `IsDevelopment()`; exporters are off unless configured (`ObservabilitySetup`) |
| 4 | Initial migration (schemas, `reference.currencies`, `admin.remote_config`); the bundle builds and applies to an empty database in CI | **Done** (step 5; CI re-runs the bundle and counts the currencies) |
| 5 | Flutter skeleton: flavors, English/Urdu with RTL, the 5-tab shell with guards, Drift v1 with snapshot and migration test, error handling and the crash wrapper, the forced-update screen (widget test plus a manual check) | **Done with a note**: all built and tested (steps 11.1–11.4); on the phone the release build runs, switches to Urdu RTL, keeps the setting across restarts and opens offline (owner's checks, 2026-12-05). **The forced update's manual check against a real API is moved to the before-release list**: `/v1/config` needs PostgreSQL, and there's no Docker here. It can be done as soon as Docker is installed (steps under "Unverified items"), or on staging in Phase 4 |
| 6 | D1 spike recorded in ADR-0002 and final (FTS5 `contentless_delete=1`, the cipher, 16 KB alignment, the open time on the reference phone, APK size change, a large sort with no plaintext temp file, `TEMP_STORE=2` in the Android build) | **Done with a note**: ADR-0002 is final (host and phone). The open time was measured on the development phone (7.1 ms normal start), not the 2–4 GB reference phone; **the reference phone and the 1 GB phone are on the before-release list** (ADR-0026 amendment) |
| 7 | Urdu typeface benchmark in ADR-0015, with a decision for dense screens | **Done with a note**: Nastaliq everywhere (p90 ≤ 3.9 ms build, ≤ 7.2 ms raster). Measured on the development phone, so **a re-run on a low-end phone is on the before-release list**; Naskh takes over dense screens if the 16 ms rule fails there |
| 8 | Design system A, Sukoon: tokens, type scale, the Phase 1–2 components in the dev-only gallery with goldens (light/dark × LTR/RTL × 1.0/2.0, Linux only), the contrast test | **Done**: step 13; 128 goldens green in CI against the bot's images (`fba4a91`), including the owner's review fixes (paisa sample sign, badge icons) |
| 9 | Money, time, ID and normalization primitives pass the Phase 1 vector suites in both stacks | **Done** (steps 3 and 10; both stacks pass every suite) |
| 10 | CLAUDE.md Commands filled in; PROGRESS lists every dependency with version, license and reason | **Done**: Commands cover the backend, mobile, device runs and the memory check; `flutter_driver` added to the dependency list (2026-12-05) |
| 11 | Memory and old phones: the scenario and `memory_check.ps1` exist; the app runs on the 1 GB API 24 emulator, the 2 GB API 36 emulator and the reference phone; the numbers are recorded against §3.4 | **Done with a note, part moved**: the scenario and the script exist and were fixed on their first device run; with the ADR-0027 method the development phone is within the budget and the alarms (Home 92.8 MiB, scenario 194.8 MiB PSS and 242 MiB RSS, Dart heap 22.9 MiB). **The API 24 / 1 GB and 2 GB runs and the 2–4 GB reference phone are on the before-release list**: the owner chose no emulators for now (ADR-0026 amendment), and the development phone isn't the reference device (owner, 2026-12-05) |

**Before-release list from Phase 1** (all under "Unverified items"): the forced update against a real
API; the 1 GB Android 7.0 and 2 GB current-Android runs (app start, memory, TLS, the database open time,
the font benchmark); the 2–4 GB reference phone (SPEC §15 targets and memory); a 32-bit-only phone for
the memory scenario; a real Keystore loss; Sentry events once a DSN exists.

**Open before merging PR #3**: push point 3's CI run (the ADR-0027 commits) going green. Nothing else
in the Phase 1 criteria is waiting on this PC.

### Phase 1 plan (approved by the owner on 2026-12-02, with changes)

Order: work that needs neither Flutter nor Android first. There are three stop points where the
owner installs tools.

| # | Step | Needs | Status |
|---|---|---|---|
| 1 | Branch and repo basics (`.gitignore`, `.editorconfig`, Dependabot); record the plan decisions | — | done |
| 2 | Shared test vectors (money, time, IDs, text) with `schema.json` and a catalog | — | done |
| 3 | .NET solution; domain primitives test-first against the vectors; vector runners and catalog test | .NET SDK | done: 250 tests, Domain line coverage 99.4% |
| 4 | API skeleton (pipeline, errors, logging, health, options, NFKC self-test, OpenAPI) and architecture tests. `/v1/config` and `/health/ready` moved to step 5, because they need the store and the database | .NET SDK | done: 284 tests |
| 5 | Database: `KitaabDbContext`, first migration (all module schemas, `reference.currencies` with 155 rows, `admin.remote_config`), migration bundle; `/v1/config` with ETag; `/health/ready` (database and bucket) | .NET SDK | done: 322 tests; the bundle builds |
| 6 | docker-compose, `.env.example`, Dockerfile, Dependabot docker and docker-compose | Docker (CI only for now) | files done. **Local Docker is postponed** (owner, 2026-12-02): WSL and Docker Desktop weren't installed when checked, so Docker-based checks run only in GitHub Actions until the owner installs Docker. The install commands were given on 2026-12-02 |
| 7 | Integration tests with Testcontainers | Docker (CI only for now) | written; **not run yet** (no Docker here). 16 tests: migrations on an empty database, revert and re-apply, the currency rows and their check constraint, the EF remote-config store, readiness and `/v1/config` against real services, SeaweedFS presigned PUT/GET (ADR-0018), and the API image's NFKC self-test. Locally they skip; with `CI=true` they fail without Docker (checked). Images come from `infra/docker-compose.yml`; a test checks every image is pinned by digest. 342 tests: 326 pass, 16 skipped here |
| 8 | CI: `backend.yml`, `security.yml`. **Push point 1** (GitHub CLI if set up, otherwise the owner pushes) | GitHub CLI | workflows written. `backend.yml`: build, format, the `openapi.json` check, unit tests with the coverage gate, architecture tests, image build, integration tests (Testcontainers, incl. the image), Trivy, `docker compose --profile api up` with readiness and `/v1/config`, the bundle re-run and the currency count, and oasdiff. `security.yml`: gitleaks over the full history, vulnerable packages, the license allowlist (`backend/allowed-licenses.json`, checked locally: 155 packages pass), and a weekly run. GitHub CLI isn't installed, so **the owner pushes** (2026-12-02). **First CI run** (PR #1, 2026-12-02): security, oasdiff and every backend step up to Trivy passed, including all 16 Docker tests. Only `docker compose up` failed: the migrations image's bundle build had no `linux-x64` restore (NETSDK1047, reproduced and fixed locally). Workflows now run on pull requests and on pushes to `main` only, so a commit isn't checked twice. **Done**: with the fix, CI was green and the owner merged PR #1 into `main` (2026-12-02) |
| — | **STOP: Flutter.** Give the owner the full Part B install list, including the C/C++ compiler the encrypted-database tests on this PC need | — | list given (2026-12-02): Flutter 3.50.1 stable (Dart 3.14.0, zip SHA-256 `33c1e3d4…e140eb`) in `E:\FLutterSDK\flutter` (no spaces; the owner's existing SDK folder, upgraded in place), the VS Code Flutter and Dart extensions, `git config --global core.longpaths true`. **No C/C++ compiler needed**: `sqlite3` 3.9.2 with `source: sqlite3mc` downloads prebuilt, SHA-256-checked SQLite3MultipleCiphers binaries, Windows x64 included. Visual Studio Build Tools ("Desktop development with C++") only if the spike falls back to compiling from source (ADR-0002 fallback 1). **Checked 2026-12-02 (`flutter doctor -v`)**: the Flutter on PATH is **3.32.4 (Dart 3.8.1) at `E:\FLutterSDK\flutter`**, not 3.50.1. 3.32 predates the `material_ui` split (3.47) and the Dart 3.14 the pins need. **Done (owner's choice, 2026-12-02): that SDK was upgraded in place, with no separate install.** It had no local changes. Its 53 "ahead" commits were all upstream 3.32 release-branch commits (HEAD = tag `3.32.4`, `6fba244`), so nothing was lost. Then `git fetch origin stable --tags` and `git reset --hard 3.50.1` (pinned to the tag, `ae9b586`, matching Google's release list), and `flutter --version` reports **Flutter 3.50.1, Dart 3.14.0**. Flutter and Dart analytics are off (`reporting=0`). `git config --global core.longpaths true` is set. `flutter doctor -v` is clean except Android toolchain and Android Studio (next stop point) and the Visual Studio C++ workload (not needed, see above). VS Code Flutter extension 3.148.0 found |
| — | **New requirement: device reach** (owner, 2026-12-02): install on as many Android phones as possible, designed for 1–2 GB RAM | — | done: ADR-0026; SPEC §2.2, §11, §15, §18 D15; PLAN §2, §3.4 (device reach, memory budget), §17.1, R6, R19, R20, §19 Phases 1, 4 and 7, §20, §21.2; ADR-0014 and ADR-0017 amended. Checked first: Flutter 3.50.1, `sqlite3` 3.9.2 (sqlite3mc) and `sentry_flutter` 10.7.0 (Sentry NDK 0.17.6) all ship armeabi-v7a, arm64-v8a and x86_64, so nothing blocks it |
| 9 | Flutter app project in `mobile/` (ADR-0026 Android settings, the ABI and manifest check scripts) | Flutter | done: `flutter create` worked with the path's space. Package `kitaab`, namespace and Kotlin package `kitaab.app`, flavors dev/staging/prod (`com.example.kitaab` + `.dev`/`.staging`, `default-flavor: dev`), minSdk 24 / target and compile 36 set explicitly, 11 hardware features `required="false"`, very_good_analysis, exact pins, Dependabot for pub (code-generation set grouped). `tool/check_apk_abis.sh` (APK and AAB) and `tool/check_manifest_reach.sh` (aapt2 badging: minSdk, the `INTERNET` permission, required features, allowlist `tool/allowed-required-features.txt`), with `tool/test/check_scripts_test.sh`: 27 pass. `INTERNET` added to the main manifest after the owner's review. Analyze clean, 1 widget test passes. No APK built yet (no Android SDK here until stop point 2), so the scripts run on real APKs first in CI (step 14) |
| 10 | Dart primitives against the shared vectors | Flutter | done: `lib/core/` money (Money, CurrencyTable, ExchangeRate, conversion, allocation, rounding, formatting), time (LocalDate, LocalTime, `localDateTimeAt`, Periods), ids (UUIDv5, deterministic IDs), text (norm-v1), errors (DomainRuleException with the shared codes). All 10 Dart suites pass (267 cases); the catalog test also checks the schema rules, that the runner registry matches the catalog, and that `assets/seed/currencies.json` is byte-identical to the contract. Mutation checks: breaking the minus sign or the U+0130 rule fails the vectors. 295 tests; `lib/core` line coverage 100% (352/352). `flutter analyze` clean |
| 11 | Flutter skeleton, in parts: **11.1** packages, code generation, flavor config, English/Urdu with RTL, the 5-tab router · 11.2 Drift v1 (`kv_settings`) with snapshot and migration test, saved language · 11.3 remote config, forced update, dev network security config · 11.4 crash reporting and global errors · 11.5 memory rules, memory scenario test, `tool/memory_check.ps1` | Flutter | **11.1 done**: config/{dev,staging,prod}.json checked against `--flavor` at startup (staging and prod refuse to start until the domain exists); gen-l10n with 22 English keys and machine-drafted Urdu; go_router `StatefulShellRoute` with Home, Transactions, Add (opens over the tabs), Reports, More, and an ordered guard list; the More tab switches language at runtime (RTL checked in widget tests); DTOs from `openapi.json` by swagger_parser (plain codecs, models only). 312 tests, analyze clean. **Server fix found on the way** (own commit): numbers sent as strings are rejected, and response schemas stay open so new server fields can't break older apps. **11.2 done**: Drift `AppDatabase` v1 with `kv_settings`, snapshot `drift_schemas/app_database/drift_schema_v1.json`, a migration test (every snapshot upgrades to the current schema; a new database matches the latest snapshot), the language saved and read before the first frame, and the PLAN §3.4 pragmas on every connection (`cache_size` 2 MB, `mmap_size` 0; `temp_store` stays at the build's default, memory: see the owner review after step 11). The host build is SQLite 3.54.1 with FTS5. 321 tests. **11.3 done**: `GET /v1/config` through the app's Dio client with `X-App-Version`, `X-Platform` and `Accept-Language` on every request; the ETag and config cached in `kv_settings`, so the forced-update decision holds offline from the first frame; refresh after the first frame (offline keeps the cached decision); a 426 from any request turns on the forced update; the guard sends every route to the forced-update screen, whose Update button opens the Play page for the running app ID (a snackbar if it can't); a newer config can also lift it. Network security config: HTTPS only with system CAs; the dev flavor also allows plain HTTP to 10.0.2.2, localhost and 127.0.0.1, matching `AppConfig`. 338 tests. **11.4 done**: last-resort handlers (`FlutterError.onError`, `PlatformDispatcher.onError`) that only log locally in debug builds; Sentry starts after the first frame when the build has a DSN and the setting is on (default on, ADR-0003), and chains its capture onto those handlers (closing it restores them, checked in the sentry_flutter 10.7.0 source); every event is scrubbed (no user, request, server name or message; exception messages dropped, a `DomainRuleException` keeps only its code; console breadcrumbs dropped, others reduced to category and time, HTTP keeps method, status and the URL without its query); no tracing, screenshots, view hierarchy or replay. The More tab has the switch; the choice is saved. 345 tests. **11.5 done**: image cache 24 MB, lowered to 12 MB after the first frame on a low-RAM phone or one with ≤ 2 GB (`device_info_plus`); memory pressure (`onTrimMemory`) empties the image cache; `integration_test/memory_scenario_test.dart` drives the real app (every destination, Add, Urdu, dark mode, three rounds), records RSS per step and fails above 220 MB peak RSS; `tool/memory_check.ps1` builds and installs the profile APK, measures Home PSS after a cold start, runs the scenario with `flutter drive --profile` while sampling `dumpsys meminfo` every second, and writes `build/memory/<device>-<date>.md` (its PSS parser is tested on Android 7 and 14 layouts, 3 pass; the script parses cleanly in Windows PowerShell 5.1). **None of it has run on a device yet**: that is stop point 2. **Step 11 done**: 349 tests, analyze clean |
| 12 | Encrypted database and the host part of the D1 spike | Flutter | done: ADR-0002 has the results (SQLite 3.54.1, SQLite3MultipleCiphers 2.7.1, FTS5 with `contentless_delete=1`, raw key, encryption proven, no temp files in a large sort, MIT). The key is created before the database; the database is in `files/db/`, excluded with the key files from backup and device transfer; an unreadable database is renamed aside, never deleted, and recorded for the Phase 2 recovery choice. 367 tests, analyze clean. The phone part of the spike is at stop point 2 |
| 13 | Design system A, Sukoon, in parts: **13.1** fonts, tokens, type scale, theme, contrast re-check · 13.2 components and the dev-only gallery · 13.3 goldens (light/dark × LTR/RTL × text scale 1.0/2.0, Linux only) | Flutter | **13.1 done**: Inter, Noto Nastaliq Urdu and Noto Naskh Arabic (variable fonts from google/fonts at a pinned commit, SHA-256 in `mobile/assets/fonts/README.md`, OFL texts on the licenses page; about 1.9 MB together); A's light and dark tokens, spacing, radius and motion; the PLAN §12.2 type scale with Nastaliq for Urdu and Inter with tabular figures for amounts; the theme follows the language and the system's dark mode, also on the data error screen; the contrast test re-checks every pair (4.5:1 text, 3:1 outline) and matches PLAN §12.1's ratios to within 0.06. 394 tests. **13.2 done**: AmountText (sign, symbol, tabular figures, kind color *and* icon, privacy mask, shrink-to-fit, always LTR), AmountKeypad (48 dp keys, haptics, LTR calculator layout in Urdu, spoken labels), CategoryTile, TransactionRow (pending and receipt badges), BudgetBar (striped fill *and* "Over budget" text, pace marker), StatTile, EmptyState, ErrorState, Skeleton (static, no shimmer), SyncStatusIndicator (icon *and* text, plural count), SettingsTile, SettingsSwitchTile, SectionHeader, AppTextField, AppBottomNav (centre Add); Lucide icons everywhere; the shell and More tab use them. The dev-only gallery (route and More entry exist only in the dev flavor) shows every component with dark, RTL (Urdu samples) and 2× text toggles, and joins the memory scenario. Its test renders every section in all 8 combinations; it found three real problems, now fixed: the gallery hid list-tile ink, the pending badge overflowed at 2× text, and fixed-aspect grid cells can't hold 200% text or Nastaliq (the Phase 4 category grid must let tiles grow; noted on CategoryTile). Mutation check: removing the badge fix fails the test. 422 tests. **13.3 done**: 128 golden tests (16 × 8) tagged `golden`: every gallery section (12, including the new CenteredScrollView) and four screens (Home, More, forced update, data error), each in light/dark × LTR/RTL × text 1.0/2.0, with the real fonts loaded (`test/goldens/flutter_test_config.dart`). They skip on Windows; **no images were made here** (owner, 2026-12-04). `GOLDENS_DRY_RUN=1` runs them all on any system without images: it found the forced-update and data error screens overflowing at 2× text (220 px on a 360 × 760 phone), now fixed with `CenteredScrollView`. `tool/update_goldens.ps1` with `tool/goldens/Dockerfile` (Ubuntu by digest, Flutter 3.50.1 by SHA-256; no community image exists for 3.50.1) regenerates them in local Docker, unverified until Docker is installed. **Step 13 done**: 422 tests pass, 128 goldens skipped here |
| 14 | CI, in parts: **14.1** check tools · 14.2 workflows. **14.1 done**: `tool/check_16kb_alignment.pl` (reads the ELF program headers of every arm64-v8a and x86_64 library in an APK or AAB, needs only perl and unzip), `tool/coverage_gate.sh` (domain line coverage, 99.7% today against 90%), both with tests (`tool/test/ci_tools_test.sh`, 11 pass); the memory parser test now runs under pwsh on Linux too. The Dart license check with PLAN §4.1's allowlist passes locally: 134 packages (BSD-3-Clause 106, MIT 23, Apache-2.0 4, BSD-2-Clause 1). | — | |
| 14.2 | CI: `mobile.yml` (analyze, format, tests with the coverage gate, the D17 generated-code check, the APK and AAB checks for ABIs, required features, minSdk and INTERNET, 16 KB alignment of 64-bit libraries, licenses, OSV-Scanner, goldens on Linux), the invisible-character check, and the Update goldens workflow. **Push point 2**: the owner pushes | Flutter | **done**: `mobile.yml` with three jobs: `checks` (format, analyze with riverpod_lint, the D17 generated-code check, tests with coverage, the 90% domain gate, the tool tests), `android` (dev release APK and AAB; the ABI check on both; minSdk 24, INTERNET and no required hardware from `aapt2`; 16 KB alignment of the 64-bit libraries with `check_16kb_alignment.pl` and `zipalign -P 16`; sizes in the run summary), `goldens` (Linux). `update-goldens.yml` regenerates the images on a branch in two jobs, started by the `update-goldens` label on a pull request from this repository whose head isn't `main` (or by `workflow_dispatch` once the workflow is on `main`). Both jobs use the PR's head commit, and the push to `HEAD:refs/heads/<branch>` fails if the branch moved, so images never pair with newer code. The jobs: so the write token never meets project code: `generate` (read-only token, no stored credentials) runs the tests with `--update-goldens` and uploads only the `.png` files; `commit` (write access, no Flutter, no project code) accepts only regular `.png` files with PNG magic bytes and safe lowercase paths under `test/goldens`, replaces the images and pushes. Artifact actions pinned by SHA: upload-artifact v7.0.2, download-artifact v8.0.2 (owner review before push point 2). `security.yml` gains `source-hygiene` (the invisible-character check and its tests) and `dart-dependencies` (OSV-Scanner 2.7.1 by SHA-256, clean locally on 142 packages; very_good_cli 1.7.0 license check, clean locally on 134). Flutter installs from Google's archive pinned by SHA-256 through `.github/actions/setup-flutter`. Running the generators again before committing found two stale Riverpod hashes, now regenerated: the D17 check works. **The golden images come from the Update goldens workflow after push point 2**: until then the `goldens` job has nothing to compare against and fails |
| — | **STOP: Android Studio** and the phone, plus two emulators for the memory test: API 24 x86_64 with 1 GB RAM and API 36 x86_64 with 2 GB RAM (ADR-0026) | — | **phone only** (owner, 2026-12-05): no emulators for now (ADR-0026 amendment); the API 24 and 1–2 GB checks are under "Unverified items", due before release. Android Studio installed by the owner. Claude checked the setup and, with the owner's approval, installed cmdline-tools 24.0 (17093898, SHA-1 checked), `platforms/android-36` and `ndk/28.2.13676358` with the new Android CLI, and accepted the licenses: the Android toolchain in `flutter doctor` is green. JDK: Android Studio's bundled OpenJDK 25.0.4.1 (owner's choice; CI uses 17) |
| 15–18 | Run on the phone, encrypted-DB spike (open time, APK size), Urdu font benchmark, the first memory measurement against PLAN §3.4, wrap-up. **Push point 3**, report | Android Studio, phone | **15 done**: the first local Android build (it needed `kotlin.incremental=false`, see "Development machine"); every CI APK check passes on it locally (three ABIs with 6 libraries each, minSdk 24, INTERNET, no required hardware, launcher name, 16 KB alignment of 12 libraries, `zipalign -P 16`); the release APK (64.5 MB universal) runs on the phone as arm64-v8a and as armeabi-v7a; the owner's manual checks all passed (tabs and Add, Urdu RTL with Nastaliq, the language kept after a restart, the gallery at dark/RTL/2×, offline in Airplane mode, the largest system text size). **16 done**: ADR-0002 phone part, configuration final. **17 done**: ADR-0015, Nastaliq everywhere. **18 done**: over the old budget at first; the owner chose to measure Home on the compiled release build; ADR-0027 accepted with the evidence; PLAN §3.4, `memory_check.ps1` (MiB, 720 × 1600, the Dart heap through the VM service) and the in-app alarm updated; within the budget and the alarms (Home 92.8 MiB, scenario 194.8 PSS / 242 RSS, Dart heap 22.9). Phase 1 acceptance review above. **Push point 3** next The memory scenario couldn't fail in profile mode and never got past round 1; fixed and re-run. Not yet pushed |

**First memory measurement** (step 18, 2026-12-05, development phone, the old PLAN §3.4 budget). Over
that budget, so Claude stopped (ADR-0026). **Resolved by ADR-0027** (accepted): Home is measured on the
compiled release build at 720 × 1600, the scenario has alarms, and everything is within them (Home
92.8 MiB, scenario 194.8 MiB PSS and 242 MiB RSS, Dart heap 22.9 MiB). The first readings below stay as
they were taken ("MB" there is MiB: the tool divided by 1,024).

`tool/memory_check.ps1` (profile build, installed just before; total PSS from `dumpsys meminfo`):

| Measure | Result | Budget |
|---|---|---|
| Total PSS on Home after a cold start | 181.7 MB (182.9 MB on a repeat) | 110 MB |
| Peak total PSS during the scenario | 228.8 MB | 150 MB |
| Peak RSS inside the app (scenario) | 264 MB (247 MB on an earlier run) | 220 MB |

RSS by step, MB: Home 209; round 1: destinations 217, Urdu 223, dark 223, gallery 251; round 2: 252,
255, 255, 258; round 3: 250, 243, 243, 245. So memory levels off after round 1 rather than climbing
(no leak seen across rounds); the component gallery at 2× text adds about 30 MB.

Home after a cold start, measured by hand to separate the build from the app (3 runs each):

| Build | Total PSS | Graphics | Code | Native heap | Java heap |
|---|---|---|---|---|---|
| Profile, just installed (what the script measures) | 182.9 MB | 49.1 MB | 45.4 MB | 24.9 MB | 9.3 MB |
| Profile, after `cmd package compile -m speed-profile` | 154.3–155.0 MB | 46.7 MB | 35.5–38.7 MB | 17.3–17.8 MB | 9.6 MB |
| **Release, after ART compile** (what users run) | **111.2–116.7 MB** | 46.6–46.9 MB | 21.3–25.8 MB | 18.3–18.5 MB | 1.9 MB |

Where the profile build's 183 MB goes: Graphics 49 MB (`EGL mtrack` 40 MB: Impeller on Vulkan, buffers
for a 1080 × 2400 screen; `Gfx dev` 8 MB), code 45 MB (`.apk mmap` 19 MB for libflutter and libapp
mapped from the APK, `.dex mmap` 18 MB before ART compiles the Java code), "Unknown" 31 MB (mostly the
Dart heap and engine allocations), native heap 25 MB. Points for the decision:
- The budget was set before any measurement (ADR-0026). The script measures a profile build straight
  after installing it, which reads about 70 MB above the release build users run; PLAN §3.4 says
  "profile". The release build is about 113 MB against 110 MB.
- Graphics (47 MB) scales with the screen. The 1–2 GB phones the budget is for usually have 720p
  screens, about half the pixels; this phone's 1080p screen makes that part larger than on them.
- This phone has 6 GB, so Android doesn't squeeze the app the way a 1 GB phone would; the real
  1–2 GB numbers come only from the before-release checks (ADR-0026 amendment).

**Decisions in the approved plan** (recorded in PLAN):
- Placeholder app IDs `com.example.kitaab` (`.dev`, `.staging`); Kotlin/Gradle namespace `kitaab.app`
  (ADR-0019).
- Hangfire arrives in Phase 2, with the outbox job (PLAN §3.3, §19 Phase 2).
- `global.json` pins SDK 10.0.401 with `rollForward: latestPatch` (PLAN §4.2).
- The .NET coverage gate is ≥ 90% on Domain and Application only (PLAN §17.1).
- The norm-v1 details from step 2 (simple case mapping, Unicode White_Space, tag `#` then trim):
  approved by the owner on 2026-12-02 (PLAN §6.12).
- **Run the Docker checks locally before every push that changes backend code** (owner, 2026-12-12,
  now that Docker Desktop is installed; it replaces 2026-12-02's "Docker runs only in CI for now"): the API image, the integration tests with `CI=true` and `KITAAB_API_IMAGE=kitaab-api:local`
  (with `CI=true` a test fails instead of skipping when Docker doesn't answer), and CI's compose checks
  ("docker compose up, with the migrations and the API" and "The migration bundle is safe to run
  again"), one at a time (6 GB), then `down`. **CI stays the final check.** Tests that need Docker
  still skip on a machine without it when `CI` isn't set (CLAUDE.md, Commands).
- Goldens are generated and compared on Linux only: CI, or Docker locally. There's an **Update
  goldens** workflow (PLAN §17.1).

**Carried forward** (deliberately not in Phase 1):
- **`--split-debug-info` and `--obfuscate`** for release builds, **with Sentry symbol upload**: Phase 2
  (owner, ADR-0027). Sentry needs the split symbols to read Dart stack traces, and `libapp.so` gets
  smaller; measure the memory effect with `memory_check.ps1` then.
- **The Impeller OpenGLES test**: Phase 7 (owner, ADR-0027). `io.flutter.embedding.android.ImpellerBackend`
  = `opengles` in the manifest, measured against Vulkan with `memory_check.ps1` and a frame-time
  benchmark (like `urdu_font_benchmark_test.dart`) before choosing; Graphics is the largest part of
  Home (18–39 MiB of `EGL mtrack`).
- `X-Device-Id` (PLAN §10.1) arrives in Phase 2 with the device identity and sessions; Phase 1 sends
  the other app headers.
- The `forced_update_shown` analytics event arrives with the consent-gated analytics client in Phase 2.
- **Unreadable database recovery** (ADR-0002 step 4): Phase 1 has the data error screen (Try again,
  then a confirmed Start fresh) and renames a database with a truly absent key aside, each set-aside
  file linked to its key entry in the key record (ADR-0002, review fixes); restore from a
  backup file and resync from the account join that screen in Phase 2, before any ledger data exists.
- Remote-config `notices` and `maintenance` are parsed and cached, but nothing shows them yet. The
  maintenance and notice overlays (PLAN §11.1) arrive in Phase 2 with onboarding.
- The rate limiter, authentication and the `426 app_version_unsupported` middleware arrive in Phase 2,
  with the first endpoints that need them. Their places in the pipeline are noted in `Program.cs`.
- The 2 MB request-body limit is configured on Kestrel. It gets its test with the first endpoint that
  accepts a body (Phase 2), against a real Kestrel server, because the in-memory test server doesn't
  apply Kestrel limits.
- **Amounts never shrink unless they can't fit** (owner, 2026-12-05). AmountText shrinks only when it
  is wider than all the space it's given, so every layout that puts an amount beside something must
  measure first (`AmountText.naturalWidth`, `StatTile.naturalWidth`) and move the amount to its own
  line or stack. TransactionRow does this itself (the text keeps at least 40% of the row; on a
  360 dp phone at 1× every amount up to Rs 1 crore stays beside the title without paisa, up to
  Rs 9,99,999.00 with). **For the Phase 2 home screen: StatTiles placed side by side must stack one
  per row at large text sizes**: on a 360 dp phone half a row is 160 px, and an income tile for
  Rs 185,000 needs 155 px at 1× and 271 px at 2× (181 px at 1× with paisa on, so with paisa they
  stack at 1× too). Decide with `naturalWidth`, as the gallery's StatTile sample does. Layout tests
  that depend on text width load the real fonts (`test/helpers/real_fonts.dart`).
- **The decimals default** (owner, 2026-12-05; SPEC F33, PLAN §6.2: off for PKR). It lives in one
  place, `lib/core/design_system/money_display.dart`: `defaultShowsDecimals(currency)` (off for PKR,
  on for other currencies with minor units, never without them) and `defaultMoneyFormatOptions`.
  AmountText, TransactionRow and StatTile take nullable options (null = that default), and
  AmountKeypad takes the currency and a nullable `decimals` setting. **How it connects to the
  Phase 2 setting** (`user_settings.decimals_by_currency`, a keyed map such as `{"PKR": true}`, empty
  by default): one provider builds a screen's `MoneyFormatOptions` for a currency from the user's
  settings: grouping, symbol, and decimals = the map's entry for that currency, or
  `defaultShowsDecimals(currency)` when it has none. So an empty map means the SPEC default on the
  device as well. Screens pass those options to the components, and the same decimals value to
  AmountKeypad. A gap to know about: options a screen builds by hand carry `MoneyFormatOptions`'
  own `decimals: true` (paisa on), because only the absence of options falls back to the currency.
  Closing that gap means making `MoneyFormatOptions.decimals` nullable, which is a change to the
  money type itself; that needs the owner's approval and wasn't made.

**Owner setup:**
- The owner pushes with GitHub Desktop until GitHub CLI is set up. At push point 1 (2026-12-02) `gh`
  wasn't installed, so the owner pushes and pastes the CI errors. Claude's session has no GitHub
  credentials.
- The repo stays at `E:\C Work\GitHub\Budget-Tracker` on Windows build 21996 (PLAN R16).
- Development phone: the owner's Redmi Note 11 (6 GB, Android 13). The SPEC §15 reference device (a
  2–4 GB phone) is still to come. See "Development phone and reference device".
- The app ID uses a placeholder until the domain is chosen, before Phase 2. So does the launcher name:
  "Budget Tracker" (+ " Dev"/" Staging"), set once in `mobile/android/app/build.gradle.kts` and in
  the iOS `Info.plist`, because "Kitaab" is never user-facing (ADR-0019).
- **Approved by the owner (2026-12-02):** the "Budget Tracker" placeholder name, and `very_good_analysis`
  with only `public_member_api_docs` turned off (this is an app, not a published package).
- **32-bit ARM:** checked on the development phone instead of a borrowed one (2026-12-05): it runs 32-bit
  apps, and the release APK installed with `adb install --abi armeabi-v7a` starts, renders (Impeller on
  OpenGLES) and opens the encrypted database. The memory scenario hasn't run as 32-bit (`flutter drive`
  installs the phone's primary ABI); a 32-bit-only phone is still worth one run before release.

**Push point 2: what to watch on the first `mobile` run** (none of it could run on this PC):
- The Android Gradle build (first ever): the launcher name (a manifest placeholder since the first
  run; see "Watch items for Part B"), the NDK 28.2 download, JDK 17, and the flavored output paths
  (`app-dev-release.apk`, `bundle/devRelease/app-dev-release.aab`).
- `aapt2 dump badging`'s real output against `check_manifest_reach.sh` (the allowlist holds only
  `android.hardware.faketouch`; a plugin may add a permission that implies a feature). The second
  run failed on the format: aapt2 prints `minSdkVersion:'24'`. The script now follows aapt2's source
  (`tools/aapt2/dump/DumpManifest.cpp`), accepts old aapt's `sdkVersion:` too, also checks the
  launcher name (`--label`), and prints the whole badging output on any failure. Still unseen: the
  real feature lines, which the run stopped before reporting.
- `zipalign -c -P 16` needs build-tools 35 or later on the runner.
- **The Gradle cache** (added after PR #3's first runs: Maven Central once answered HTTP 429 while
  Gradle resolved plugins). The `android` job restores `~/.gradle/caches` and `~/.gradle/wrapper`, and
  saves them right after a successful build when the key is new, from any branch. The key hashes the
  Gradle files, `pubspec.lock` and the Flutter setup action. A cache saved by PR #3 is visible only to
  PR #3's runs (GitHub's scoping); `main` saves its own on its first push run after the merge. Check
  on the next run: "Save the Gradle cache" ran, and the run after it logs a cache hit.
- `goldens` fails until the `update-goldens` label has made the images and `mobile` has run on the
  bot's commit (approve its waiting runs in the Actions tab; closing and reopening the PR, or pushing
  the next commit, also works).

**Watch items for Part B:**
- **NFKC Unicode versions differ.** `unorm_dart` 0.3.4 has Unicode 18 data; the API's ICU (Ubuntu
  noble) is older. Characters that exist in both versions normalize the same (Unicode's stability
  policy), so all 44 norm-v1 vectors agree, including three beyond U+FFFF. A character added after the
  server's Unicode version could normalize differently on the two stacks, giving a tag or keyword a
  different deterministic ID.
  **Owner's direction for the Phase 3 plan (2026-12-02):** store each tag's and keyword's normalized
  key with the row, so the server recomputes the UUIDv5 from the stored key and never runs NFKC itself.
  That removes the risk instead of only detecting it. Normalization then happens only on the device
  (the server's NFKC self-test stays for any other use). The Phase 3 plan must state how the server
  validates the stored key (for example non-empty, length limits, no characters `norm-v1` removes).
- **Dart 3.14 constructor syntax.** `very_good_analysis` 11.1.0 enables
  `unnecessary_type_name_in_constructor`, so constructors are written `const new(...)`,
  `factory of(...)`; `dart fix --apply` converts them.
- **`decimal` isn't used** (PLAN §4.3 updated): `BigInt` does exact rates and rounding, like C#.
- **The Android Gradle config is built only by CI so far.** There's no Android SDK on this PC until stop
  point 2. The first `mobile` run (PR #3) failed with "Product Flavor dev contains custom resource
  values, but the feature is disabled": AGP 9.0 changed `android.defaults.buildfeatures.resvalues` from
  true to false. **Decision: the launcher name moved from `resValue` to a manifest placeholder**
  (`manifestPlaceholders["appName"]` per flavor, `android:label="${appName}"`), rather than turning
  `buildFeatures.resValues` back on. Why: placeholders need no build feature and no generated resource,
  AGP 9 changed nothing about them, and the Flutter Gradle plugin's own `applicationName` placeholder
  sets one key on `defaultConfig`, so the two merge. The cost: the label is a plain string, not a
  resource, so it can't be localized. That's fine for the placeholder "Budget Tracker" (ADR-0019); an
  Urdu launcher name later moves to string resources in each flavor's source set. CI now checks the dev
  APK's launcher name is "Budget Tracker Dev" (`check_manifest_reach.sh --label`: `application-label:`,
  or the always-printed `application: label=` when the APK has no default-locale resources).
- **AGP 9 read-through** (2026-12-04, against the AGP 9.0–9.3 release notes, because CI shows one
  Android error per run and this PC can't build Android). Checked `settings.gradle.kts`, both
  `build.gradle.kts` files, `gradle.properties`, the wrapper and the manifests:
  - **Changed: AGP 9.3.1 → 9.3.3** (same minor line, still Gradle 9.5.0). The 9.3.2 notes fix "AGP 9.3
    lint crashes on JDK 17 --- NoSuchMethodError: java.util.List.removeLast()", and release builds run
    lint-vital on the JDK 17 that CI uses. 9.3.3 fixes "AGP intermittently produces dex files that
    fail verification and crash app on launch" and an R8 file name that's invalid on Windows. The
    Flutter 3.50.1 template still writes 9.3.1, so `flutter create` output will differ from ours here.
  - **Fine as is**: Gradle 9.5.0 (9.3's minimum), JDK 17, NDK pinned to Flutter's 28.2.13676358 (also AGP 9's default), KGP 2.4.20 (9.x needs
    2.2.10+). `targetSdk` is set, so the new targetSdk-from-compileSdk default doesn't apply.
    `android.useAndroidX=true` is now the default anyway. `MainActivity` uses no `R` constants, so the
    non-final app R class changes nothing. The Flutter plugin uses `proguard-android-optimize.txt` (not
    the now-disallowed `proguard-android.txt`) and adds `proguard-rules.pro` only if it exists, so
    `android.proguard.failOnMissingFiles` doesn't fail.
  - **Kept, with a deadline**: `android.newDsl=false` and `android.builtInKotlin=false` come from the
    Flutter template (its Gradle plugin still uses the old variant API and applies `kotlin-android`
    itself). The 9.0 notes say the `newDsl` opt-out goes away in AGP 10.0; moving to AGP 10 waits for
    a Flutter release that supports it.
  - **Can't verify until the build runs**: AGP 9's R8 changes on our plugins' code and consumer rules
    (strict full-mode keep rules, global options in consumer rules now disallowed, 9.1 repackaging
    into the default package, 9.2 `-keepattributes` wildcards), which could break the release build or
    only show at runtime (reflection or JNI in sentry_flutter, flutter_secure_storage, sqlite3,
    device_info_plus); lint-vital findings on the manifest; build tools 36.0.0 (AGP 9's minimum) on
    the runner, or AGP downloading them; whether 9.3.3 works with Flutter 3.50.1's
    Gradle plugin (it's a patch release, so expected). Runtime effects are checked on the phone at stop
    point 2. **Checked 2026-12-05**: the R8-shrunk release build runs on the phone (arm64-v8a and
    armeabi-v7a) with no crash in logcat. The database opens (sqlite3, flutter_secure_storage), the
    language switch and its saved setting work, and the low-RAM check (device_info_plus) ran.
    sentry_flutter's native side stays unexercised until a DSN exists.
- **One accepted OpenAPI breaking change, to remove after PR #3 merges.** oasdiff on PR #3 reported
  `[response-property-pattern-removed]` for `GET /v1/config`: the 400 response's `status` lost its
  pattern `^-?(?:0|[1-9]\d*)$`, a deliberate result of strict JSON numbers (step 11.1). No client
  uses the API yet. `contracts/oasdiff-err-ignore.txt` accepts exactly that change through oasdiff's
  `--err-ignore`, and the check stays on. Tested locally with oasdiff 1.41.0 (Windows build, checked
  against the release checksums): with the file, main's document against ours passes; without the
  entry (comments only) it fails; a different status, a different method, or the check ID alone
  doesn't match; and removing the path from a copy still fails as `api-path-removed-without-deprecation`.
  **Once PR #3 is merged into `main`, delete the entry** (keep the file and its comments for the next
  accepted change).
- **The `flutter: 3.50.1` pin in `mobile/pubspec.yaml` must change with any Flutter upgrade.** Pub
  refuses to resolve on any other Flutter version, so the SDK, `pubspec.yaml`, CI's Flutter version
  and PLAN §4.3 move together in one commit.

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
- `docs/decisions/0001`–`0018`: ADRs.
- `docs/SPEC.md`: the approved changes (list below).
- `.gitattributes`: LF line endings; generated files marked `linguist-generated` (ADR-0008).

**Review** (owner's answers, the same day; this branch):
- **Approved**:
  - ADR-0018: SeaweedFS
  - permanent internal name Kitaab
  - 12-month audit retention
  - Hangfire.PostgreSql
  - the C# vector-runner rule
  - the CLAUDE.md update
  - a placeholder app ID in Phase 1
  - every §2.4 design choice
- **Changed**:
  - iOS isn't the first v1.1 sub-phase. It's its own sub-phase once the owner has an iPhone.
  - Period names now depend on the start day: 1–15 or 16–31 (ADR-0023).
  - A forgotten PIN can be reset with the phone's screen lock (ADR-0024).
- **Technical fixes**:
  - the `-extra` chiseled image, plus an NFKC startup self-test
  - FTS5 `contentless_delete=1`
  - EXIF orientation test photos in Phase 4
- **New**: `docs/design/visual-directions.html` previews the three directions as real screens.

### ADRs

| ADR | Title | Status |
|---|---|---|
| 0001 | v1 ships on Android only | Accepted (amended in review: iOS is its own v1.1 sub-phase) |
| 0002 | Local DB encryption: SQLite3MultipleCiphers | Accepted; configuration final after the Phase 1 spike (host and phone, 2026-12-05) |
| 0003 | Crash reporting: Sentry, on by default | Accepted |
| 0004 | Product analytics: PostHog Cloud EU | Accepted; amended 2026-12-18 (our own client on the capture v1 API, not `posthog_flutter`) |
| 0005 | Hosting: DigitalOcean fra1; staging only during development | Accepted |
| 0006 | Transactional email: Postmark over SMTP | Accepted (iOS reference updated) |
| 0007 | Build and release: GitHub Actions only in v1 | Accepted (iOS reference updated) |
| 0008 | Generated code is committed and verified in CI | Accepted |
| 0009 | Deterministic ID rules | Accepted |
| 0010 | Merge rules for collections, and what `baseVersion` is for | Accepted |
| 0011 | Local book data deleted only on confirmed revocation | Accepted |
| 0012 | Refresh-token grace window of 60 seconds | Accepted |
| 0013 | Deleted data can remain in backups for up to 60 days (disclosed) | Accepted |
| 0014 | Dependency and native-library policy | Accepted |
| 0015 | Urdu typeface: Noto Nastaliq Urdu, Naskh fallback | Accepted; Phase 1 benchmark done (2026-12-05): Nastaliq everywhere, re-checked on a low-end phone before release |
| 0016 | Owner decisions from Phase 0 (D20) | Accepted (amended in review: internal name, app ID timing) |
| 0017 | SPEC §18 defaults confirmed | Accepted |
| 0018 | Local S3 store: SeaweedFS instead of MinIO (RustFS fallback) | Accepted (review) |
| 0019 | "Kitaab" is the permanent internal name | Accepted (review) |
| 0020 | Security audit log: 12 months, pseudonymized on account purge | Accepted (review) |
| 0021 | Hangfire.PostgreSql under the Hangfire LGPL exception | Accepted (review) |
| 0022 | Shared test vectors: each stack runs a suite once it uses the rule | Accepted (review) |
| 0023 | Naming budget and report periods | Accepted (review) |
| 0024 | Reset a forgotten app PIN with the phone's screen lock (asked once, default on) | Accepted (review; consent step added at approval) |
| 0025 | Visual direction: A, Sukoon | Accepted (approval) |
| 0026 | Install on as many Android phones as possible (minSdk 24, three ABIs, no required hardware, 1–2 GB RAM) | Accepted (owner, Phase 1); amends 0014 and 0017; amended 2026-12-05: no emulators until release |
| 0027 | Memory budget: what is measured, and the numbers (MiB; Home on the compiled release build at 720 × 1600) | Accepted (owner, 2026-12-05, with changes); PLAN §3.4 updated |
| 0028 | Re-authentication tokens: purpose-bound, single-use, in a header (five wrong passwords end the session) | Accepted (owner, 2B plan, 2026-12-07); built in 2B1 push 3 |
| 0029 | Account recovery links: the 7-day email-change revert (bound to a per-change stamp) and the deletion cancel | Accepted (owner, 2B plan Q1–Q3, 2026-12-07); revert built in 2B1 push 4, cancel in 2B2 |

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
| §16 environments (review) | Local S3 store is SeaweedFS; RustFS is the fallback | 0018 |
| §18 | Decision column replaced with Phase 0 results | 0002–0008, 0016, 0017 |
| Status line (approval) | Phase 0 approved; ADRs 0001–0025 | — |
| §2.7 (approval) | Direction A, Sukoon, chosen | 0025 |
| F4 (approval) | Forgotten PIN: one-time, default-on reset with the phone's screen lock, and what happens without it | 0024 |
| §14 Retention (approval) | Security audit events: 12 months, pseudonymized on account purge | 0020 |

### SPEC.md changes made in Phase 1 (owner-requested)

| Section | Change | ADR |
|---|---|---|
| Status line, §2.2, §11 Android, §15 Memory and Size, §18 D15 | Device reach: 1–4 GB typical, designed for 1–2 GB; minSdk 24 kept; three ABIs checked in CI; no required hardware; memory budget; download size is per device; 16 KB check on 64-bit libraries | 0026 |

### CLAUDE.md changes (owner-approved in review, or asked for by the owner)

- Project: "ships to the Play Store in v1 and the App Store in v1.1" (ADR-0001).
- Commands: the local services line names PostgreSQL, SeaweedFS (local S3) and Mailpit (ADR-0018).
- Phase 2: Google sign-in only. Apple moves with iOS (ADR-0001).
- v1.1: the iOS release is its own sub-phase, starting once the owner has an iPhone, with its position
  chosen then. Team books stay first.
- Commands, 2C push 7 (owner, 2026-12-16): every script command as `powershell -NoProfile -ExecutionPolicy Bypass
  -File …` (`memory_check.ps1`, its parser test, `update_goldens.ps1`); new lines for `tool/dev_phone.ps1` and for the
  tests against the real API (`KITAAB_API_URL`, tag `api`).

## Dependencies added

Each dependency is added here when it's introduced. Licenses are read from the package's own metadata
(the nuspec on nuget.org) at that time, not from memory.

| Package | Version | License | Reason | Phase |
|---|---|---|---|---|
| xunit.v3 | 4.0.4 | Apache-2.0 | Test framework, on the Microsoft Testing Platform | 1 |
| Shouldly | 4.3.0 | BSD-3-Clause | Test assertions | 1 |
| coverlet.MTP | 10.1.1 | MIT | Coverage and the ≥ 90% gate on Domain and Application | 1 |
| Microsoft.AspNetCore.OpenApi | 10.0.16 | MIT | OpenAPI document | 1 |
| Microsoft.Extensions.ApiDescription.Server | 10.0.16 | MIT | Writes `contracts/openapi.json` on every build | 1 |
| Scalar.AspNetCore | 3.5.0 | MIT | API reference page, Development only | 1 |
| Serilog | 4.4.2 | Apache-2.0 | The scrubbing enricher in Infrastructure | 1 |
| Serilog.AspNetCore | 10.0.0 | Apache-2.0 | Logging host integration and request logging | 1 |
| Serilog.Formatting.Compact | 3.1.0 | Apache-2.0 | Compact JSON logs to stdout | 1 |
| Serilog.Sinks.OpenTelemetry | 4.3.1 | Apache-2.0 | Logs over OTLP when an endpoint is set | 1 |
| OpenTelemetry.Extensions.Hosting, .Exporter.OpenTelemetryProtocol | 1.22.0 | Apache-2.0 | Traces and metrics; exported only when an endpoint is set | 1 |
| OpenTelemetry.Instrumentation.AspNetCore, .Instrumentation.Http | 1.21.0 | Apache-2.0 | Traces and metrics; exported only when an endpoint is set | 1 |
| Sentry, Sentry.AspNetCore | 7.1.0 | MIT | Error reporting, off without a DSN; events scrubbed (ADR-0003) | 1 |
| Microsoft.AspNetCore.Mvc.Testing | 10.0.16 | MIT | In-memory API host for tests | 1 |
| TngTech.ArchUnitNET.xUnitV3 | 0.13.5 | Apache-2.0 | Architecture tests | 1 |
| Microsoft.EntityFrameworkCore, .Design | 10.0.16 | MIT | ORM and migrations (Design is build-time only) | 1 |
| Npgsql.EntityFrameworkCore.PostgreSQL | 10.0.4 | PostgreSQL | EF Core provider | 1 |
| Npgsql.OpenTelemetry | 10.0.4 | PostgreSQL | Database tracing | 1 |
| EFCore.NamingConventions | 10.0.1 | Apache-2.0 | snake_case names | 1 |
| Microsoft.Extensions.Diagnostics.HealthChecks.EntityFrameworkCore | 10.0.16 | MIT | Database readiness check | 1 |
| AWSSDK.S3 | 4.1.4.3 | Apache-2.0 | Object storage (bucket readiness now; attachments in Phase 4) | 1 |
| Testcontainers, Testcontainers.PostgreSql | 4.17.0 | MIT (dependencies: Docker.DotNet.Enhanced, SSH.NET, SharpZipLib, BouncyCastle.Cryptography, all MIT) | PostgreSQL, SeaweedFS and the API image in integration tests | 1 |
| dotnet-ef (local tool) | 10.0.15 | MIT | Migrations and the migration bundle | 1 |
| material_ui | 1.12.0 | BSD-3-Clause | Material widgets (separate package since Flutter 3.47) | 1 |
| very_good_analysis (dev) | 11.1.0 | MIT | Strict lints | 1 |
| flutter_driver (dev, SDK) | SDK (Flutter 3.50.1) | BSD-3-Clause | The memory scenario's driver samples the Dart heap through the VM service (`test_driver/memory_driver.dart`, ADR-0027). Already in the lockfile through integration_test; now direct | 1 |
| uuid | 4.7.0 | MIT (dependencies: crypto 3.0.8, fixnum 1.1.1, both BSD-3-Clause) | UUIDv5 now (it hashes `utf8.encode(name)`, checked in its source); UUIDv7 from Phase 3 | 1 |
| unorm_dart | 0.3.4 | MIT | NFKC for norm-v1 (Unicode 18 data) | 1 |
| meta | 1.19.0 | BSD-3-Clause | `@immutable` for pure-Dart value types; the version Flutter pins | 1 |
| flutter_riverpod / riverpod_annotation | 3.5.0 / 4.0.8 | MIT | State and dependency injection | 1 |
| go_router | 18.2.0 | BSD-3-Clause | Routing (no `package:flutter/material.dart` import, so no compatibility bridge; R15) | 1 |
| flutter_localizations (SDK) / intl | SDK / 0.20.3 | BSD-3-Clause | gen-l10n output (Material's own localizations now come from `material_ui`) | 1 |
| dio | 5.11.1 | MIT | HTTP (remote config in 11.3) | 1 |
| drift / sqlite3 | 2.36.0 / 3.9.2 | MIT / MIT | Local database (11.2); sqlite3 with `source: sqlite3mc` (D1) | 1 |
| path_provider | 2.1.6 | BSD-3-Clause | Database file location | 1 |
| clock | 1.1.3 | Apache-2.0 | Injected clock | 1 |
| package_info_plus / device_info_plus | 10.2.2 / 13.3.0 | BSD-3-Clause | App version for forced update; `isLowRamDevice` and total RAM for the memory rules (no Kotlin channel needed) | 1 |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause | The database key in Android Keystore-backed storage (ADR-0002); its Android minSdk is 24 | 1 |
| Fonts: Inter, Noto Nastaliq Urdu, Noto Naskh Arabic | google/fonts commit `659809e` | OFL-1.1 | Bundled type (PLAN §4.3, §12.2; ADR-0015, ADR-0025); hashes in `mobile/assets/fonts/README.md` | 1 |
| flutter_lucide | 1.84.0 | MIT (Lucide icons: ISC) | The single icon set (PLAN §4.3, §12) | 1 |
| url_launcher | 6.3.3 | BSD-3-Clause | Opens the store page from the forced-update screen | 1 |
| sentry_flutter | 10.8.0 | MIT | Crash reporting (11.4; ADR-0003) | 1 |
| build_runner / riverpod_generator / drift_dev (dev) | 2.17.1 / 4.0.10 / 2.36.0 | BSD-3-Clause / MIT / MIT | Code generation; the set resolves with analyzer 14.7.0, build 5.0.0, source_gen 4.3.1, dart_style 3.1.14, as PLAN §4.3 expects | 1 |
| swagger_parser (dev) | 2.4.0 | MIT | DTOs from `openapi.json` (D6) | 1 |
| mocktail (dev) | 1.0.5 | MIT | Test doubles | 1 |
| riverpod_lint (analyzer plugin) | 3.2.0 | MIT | Riverpod lints through `plugins:` in `analysis_options.yaml` | 1 |
| integration_test (SDK, dev) | SDK | BSD-3-Clause | The memory scenario (11.5) | 1 |
| Android Gradle Plugin / Kotlin Gradle Plugin / Gradle | 9.3.3 / 2.4.20 / 9.5.0 | Apache-2.0 | The Android build (Flutter 3.50.1 template versions, with AGP raised from 9.3.1 for the 9.3.2 and 9.3.3 fixes) | 1 |
| Images: `postgres:18.7`, `chrislusf/seaweedfs:4.57`, `axllent/mailpit:v1.35.0`, `dotnet/sdk:10.0.405-noble`, `dotnet/aspnet:10.0.16-noble-chiseled-extra` (both moved from 10.0.404 and 10.0.15 in 2B2 push 2c) | by digest | PostgreSQL, Apache-2.0, MIT, MIT, MIT | Local services, tests and the API image (Testcontainers also pulls its `testcontainers/ryuk` cleanup image, MIT) | 1 |
| CI: actions/checkout 7.0.1, actions/setup-dotnet 6.1.0 | by SHA | MIT | Workflows | 1 |
| CI: actions/cache (`restore` and `save`) 6.1.0 | by SHA (`55cc834`) | MIT | Gradle cache in the `android` job, after Maven Central returned HTTP 429 on PR #3. Chosen over gradle/actions/setup-gradle 6.4.1, whose default cache provider (`gradle-actions-caching`) is proprietary | 1 |
| CI tools: gitleaks 8.30.1, Trivy 0.77.0, oasdiff 1.41.0 | by SHA-256 | MIT, Apache-2.0, Apache-2.0 | Secret scan, image scan, OpenAPI breaking changes. Not updated by Dependabot | 1 |
| nuget-license (local tool) | 4.0.19 | Apache-2.0 | License gate in CI (step 8) | 1 |
| Hangfire.Core / Hangfire.AspNetCore / Hangfire.NetCore | 1.8.25 | LGPL-3.0-or-later (or a paid commercial licence; we use LGPL), under ADR-0021 (amended: NetCore comes with AspNetCore) | Background jobs in the API process (PLAN §3.3): the outbox, the grace-copy erasure, the throttle purge. The licence gate allows exactly these versions through `backend/license-overrides.json` | 2 |
| Hangfire.PostgreSql | 1.21.1 | LGPL-3.0 (ADR-0021) | Hangfire storage in the `hangfire` schema | 2 |
| Newtonsoft.Json | 13.0.4 | MIT | Hangfire.Core needs it (≥ 11.0.1); referenced directly because 11.0.1 has a high-severity advisory (GHSA-5crp-9r3c-p9vr) | 2 |
| Microsoft.Bcl.Cryptography | 10.0.16 | MIT | Microsoft.IdentityModel.Tokens 8.19.2 (from JwtBearer) needs it (≥ 10.0.2); referenced directly because 10.0.2 has a high-severity advisory (GHSA-jhxf-6qff-p2jg) | 2 |
| MailKit (with MimeKit.Core 5.1.0, BouncyCastle.Cryptography 2.7.0) | 5.1.0 | MIT | SMTP to Mailpit and, from Phase 4, Postmark (PLAN §4.2). MailKit 5 sends a `SendRequest` (checked in its XML docs) | 2 |
| Microsoft.AspNetCore.Authentication.JwtBearer (with Microsoft.IdentityModel.* 8.19.2) | 10.0.16 | MIT | ES256 access tokens: issuing (JsonWebTokenHandler) and validating | 2 |
| Microsoft.AspNetCore.Identity.EntityFrameworkCore (with Microsoft.Extensions.Identity.Core/Stores) | 10.0.16 | MIT | Identity's user model and tables (SPEC F2) and its PBKDF2 hasher | 2 |
| Microsoft.AspNetCore.DataProtection.EntityFrameworkCore | 10.0.16 | MIT | Data Protection keys in `identity.data_protection_keys`, encrypted with an X.509 certificate | 2 |
| Microsoft.Extensions.TimeProvider.Testing (tests) | 10.11.1 | MIT | `FakeTimeProvider` for the token, throttle and link-lifetime tests | 2 |
| Common-password list: SecLists `Passwords/Common-Credentials/100k-most-used-passwords-NCSC.txt` | commit `6169e3d4ed5e894505f024c83a56d10fdc2ee025` (github.com/danielmiessler/SecLists, `master`, read 2026-12-06); 99,840 lines, 835,538 bytes, SHA-256 `c2e5696882c603b76bb67a47ee970897e5a76fc4c3f5547abe3d0ca340c576e0` | MIT (Copyright (c) 2018 Daniel Miessler; the licence file is next to it, `SecLists-LICENSE.txt`) | The password policy's common list (PLAN §10.2). Embedded unmodified in `Kitaab.Domain` (`Identity/Resources/`); a unit test checks the hash. The source NCSC list's own origin isn't stated in the SecLists folder README. Only the 9,307 entries with 10 or more characters matter (shorter ones fail the length rule). Checked with `check_invisible_chars.pl`: clean | 2 |

**Not added in Phase 2 (2A), though PLAN §4.2 listed it:** Microsoft.Extensions.Http.Resilience. Its only
2A use was the HIBP call, and catching its timeout and circuit-breaker exceptions would mean naming Polly
types in our code (PLAN §4.1 allows Polly only indirectly). The HIBP client makes its own two attempts of
1 s each instead. Respawn isn't used either: each integration test gets its own database.

**2B adds no package.** Google sign-in uses `Microsoft.IdentityModel.Protocols.OpenIdConnect` 8.19.2 (MIT),
already in the build through JwtBearer, to fetch and parse Google's documents. Its keys are cached by a
small class of ours (`GoogleSigningKeys`), not by IdentityModel's `ConfigurationManager`, whose
`RequestRefresh` only refreshes in the background in 8.19.2 (PLAN §10.2). The entitlements cache uses
`IMemoryCache` from the ASP.NET Core shared framework.

**2C push 5 adds `google_sign_in`** (owner's approval for its Android libraries: ADR-0030, amending ADR-0014).
Dart packages, each BSD-3-Clause (pubspec and `LICENSE`, "The Flutter Authors"), checked by CI's Dart licence
gate:

| Package | Version | License | Reason | Phase |
|---|---|---|---|---|
| google_sign_in | 7.2.0 | BSD-3-Clause | Google sign-in on the device: the ID token the API checks (SPEC F2, PLAN §10.2). Direct | 2 (2C) |
| google_sign_in_android | 7.2.20 | BSD-3-Clause | Its Android implementation, through Credential Manager (minSdk 24, no `.so`) | 2 (2C) |
| google_sign_in_platform_interface | 3.1.0 | BSD-3-Clause | Its shared interface | 2 (2C) |
| google_sign_in_ios | 6.4.1 | BSD-3-Clause | Its iOS implementation (comes with the plugin; iOS is v1.1) | 2 (2C) |
| google_sign_in_web | 1.1.3 | BSD-3-Clause | Its web implementation (comes with the plugin; not built) | 2 (2C) |
| google_identity_services_web | 0.3.3+1 | BSD-3-Clause | Used by the web implementation (not built) | 2 (2C) |

Android (Gradle) libraries that `google_sign_in_android` brings in, read on 2026-12-14 from `./gradlew
:app:dependencies --configuration devReleaseRuntimeClasspath` with each licence from its POM in the Gradle
cache. Under a PLAN §4.1 licence: `androidx.credentials:credentials` 1.6.0 and
`androidx.credentials:credentials-play-services-auth` 1.6.0 (Apache-2.0). **Not under a PLAN §4.1 licence,
allowed only through this plugin, unmodified, from Google's Maven repository (ADR-0030):**

| Library | Version | License |
|---|---|---|
| com.google.android.libraries.identity.googleid:googleid | 1.2.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-auth | 22.0.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-auth-api-phone | 18.0.2 | Android Software Development Kit License |
| com.google.android.gms:play-services-auth-base | 18.0.10 | Android Software Development Kit License |
| com.google.android.gms:play-services-auth-blockstore | 16.4.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-base | 18.5.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-basement | 18.9.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-fido | 21.0.0 | Android Software Development Kit License |
| com.google.android.gms:play-services-identity-credentials | 16.0.0-alpha08 | Android Software Development Kit License |
| com.google.android.gms:play-services-tasks | 18.2.0 | Android Software Development Kit License |

A newer version of these libraries is covered only while its licence stays the Android Software Development
Kit License; record it in this table. Any other Android library outside PLAN §4.1 needs the owner's approval
first. **CI doesn't check Android libraries' licences** (open item under the resume point): check by hand with
the two steps above after any plugin update. The four `io.flutter` artifacts (the pinned engine) have no
licence in their POMs; they're Flutter's engine (BSD-3-Clause) and were in the build before this push.
None of the ten ships native code: each AAR, listed from the Gradle cache with `jar tf` (Android Studio's JBR),
holds a `classes.jar` and no `.so` or `jni/` folder (checked on 2026-12-14 after the owner's push 5 review; the
first check used `unzip -l`, which Git Bash on this PC lacks, and read nothing).

**2C push 4 adds no package.** The re-auth sheet, the account actions and the deleted-account screen use
what's already here (Riverpod, go_router, Dio through the existing `ApiClient`, `flutter_lucide`'s `trash`,
`mail_pen` and `key_round`). No connectivity package was added, so Delete account isn't disabled offline: the
re-auth answers with the offline message and nothing is sent (row 4's deviation).

**2C push 3 adds no package.** The clipboard is read with Flutter's own `Clipboard` and emptied through the
app's `kitaab/platform` channel (`MainActivity.kt`); deep links come through Flutter's built-in deep linking,
so `app_links` isn't needed (PLAN 2C §8).

**2C push 2 adds no package.** The device name's grapheme-safe cut uses `characters` through Flutter's own
re-export (`package:flutter/widgets.dart` shows `StringCharacters`), so it isn't a direct dependency (PLAN 2C
§8). `device_info_plus` 13.3.0 (already here) gives Android's user-set device name (`AndroidDeviceInfo.name`),
the manufacturer and the model; `flutter_secure_storage` 11.2.0 (already here) holds the device ID and the
session with the database key's options.

**Rejected in Phase 1:** JsonSchema.Net 9.7.1. Its nuspec license is the Open Source Maintenance Fee EULA
(`OSMFEULA.txt`), which isn't permissive. The catalog test checks the schema rules itself instead.

**Changed from PLAN §4.2 in Phase 1:** xunit.v3 4.x can't run through VSTest on the .NET 10 SDK, so
`global.json` opts into the Microsoft Testing Platform. That drops Microsoft.NET.Test.Sdk and
xunit.runner.visualstudio, and coverlet.MTP replaces coverlet.collector and ReportGenerator. PLAN §4.2 is
updated.

The design preview isn't app code and adds no dependency. It embeds 33 Lucide icons (lucide-static
1.73.0, ISC) and loads fonts from Google Fonts (OFL).

## Machine-drafted Urdu awaiting native review

- `backend/src/Kitaab.Infrastructure/Email/Templates/ur.json` (Phase 2, 2B1), in the style the owner
  approved in 2A ("ری سیٹ کریں", "پاس ورڈ بنائیں"): `google_link_reset` (set your password to use Google
  sign-in), `google_linked` (Google sign-in was added; reworded in push 2b with the two things to do if it
  wasn't the owner) and `verify_email_in_app` (push 2b: confirm in the app; the link doesn't work in a
  browser). Push 3: `password_changed`, `password_added` and `google_unlinked`. Push 4: `email_change_verify`,
  `email_change_requested`, `email_change_address_taken` and `email_changed`. All are in CI's "emails" artifact.
- The same file (Phase 2, 2B2 push 2), same style: `account_deletion_scheduled` (the account will be deleted on
  a date; the device that deleted it; "Keep my account" with a new password), its resent form without the
  device line (`account_deletion_scheduled.resent.ur.html` in the artifact), `account_restored` (restored with a
  new password; reset now if it wasn't you) and `account_deletion_cancelled` (the address is back, the deletion
  cancelled; a 1-hour link to choose a password). "حذف" for delete, "بحال" for restore. 2B2 push 5 reworded
  `account_deletion_scheduled` ("آپ کے پاس {{until}} تک کا وقت ہے", the link to open "{{until}} سے پہلے") and
  added the paragraph for someone who never made an account.

- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 2): the 29 `error*` texts for the API's codes (offline, rate
  limited, service unavailable, update required, the generic error with and without its reference, the
  sign-in, session, Google, re-auth, email, password and link codes). "Settings, then Account" and "Forgot
  password" use the email templates' own Urdu (`ur.json`) word for word; a test checks both against the
  template file.
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 3): **the replaced `errorAuthLinkRequiresVerification`** (owner's
  fix 2 on push 2), now "اپنی ای میل دیکھیں: ہمارے بھیجے گئے لنک سے ایک گھنٹے کے اندر اپنا پاس ورڈ بنائیں، پھر
  Google سے دوبارہ کوشش کریں۔" (English: "Check your email: choose your password with the link we sent (it
  lasts 1 hour), then try Google again."). And the 77 new texts of the push 3 screens: the buttons (سائن اِن
  کریں، اکاؤنٹ بنائیں، سائن آؤٹ کریں، لنک پیسٹ کریں، دوبارہ بھیجیں and the rest, `action*`), the fields and the
  live password hint (`field*`, `passwordRuleHelper`, `errorFieldRequired`), Create account, Forgot password
  and Check your email (`createAccount*`, `forgotPasswordBody`, `checkEmail*`: they never say whether an
  account exists, nor how long a link lasts), the verify banner (`verifyBanner*`, `verifyLinkSent`), Paste the
  link (`pasteLink*`), the five link screens (`link*`), Settings and Account (`settingsTitle` "سیٹنگز" and
  `settingsAccount` "اکاؤنٹ", as the emails write them, checked by a test against `ur.json`; `account*`),
  Sessions and Sign out (`session*`, `signOut*`, `signedOut`). "Google" stays in Latin letters in these
  texts, as in the emails (but five push 2 texts wrote گوگل until push 4: see the next entry).
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 4): **"Google" in Latin letters, in place of گوگل**, in
  `errorVerifyRequiresSignIn` (the owner's request on push 3's review) and in the four other push 2 texts that
  also wrote it (`errorAuthSocialTokenInvalid`, `errorAuthLinkRequiresSignIn`, `errorAuthProviderConflict`,
  `errorAuthProviderUnavailable`; seven places in all). Push 3's report and log said only
  `errorVerifyRequiresSignIn` did; that was wrong. A test now checks that no Urdu text in `app_ur.arb` or
  `ur.json` writes گوگل. And the 29 new texts of the push 4 screens: the buttons and a field (`actionConfirm`,
  `actionDone`, `actionDeleteAccount`, `actionWhatNow`, `fieldNewEmail`), Settings › Account's new rows and
  notice (`accountChangeEmail`, `accountChangePassword`, `accountAddPassword`, `accountDelete`,
  `accountGoogleUnproven`), the re-auth sheet (`reauthTitle`, `reauthBody`, `reauthWrongPassword`: it says only
  that the password is wrong, with no count), change and add password (`changePasswordBody`, `addPasswordBody`,
  `changePasswordGoogleWarning`, `passwordChangedDone`, `passwordAddedDone`, `passwordGoogleRemoved`), change
  email (`changeEmailBody`, `changeEmailSent`: the same text whether or not the new address is free), delete
  account (`deleteAccountWhat`, `deleteAccountNow`, `deleteAccountLater`, `deleteAccountKeep`) and the
  deleted-account screen (`accountDeletedTitle`, `accountDeletedBody`, `accountDeletedNotYou`,
  `accountDeletedNoEmail`). The gallery's two destructive samples ("اکاؤنٹ ڈیلیٹ کریں", "میرا اکاؤنٹ ڈیلیٹ
  کریں") aren't shipped.
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 5): **the changed `changeEmailSent`** (owner's fix on push 4: an
  email arrives only if the new address is free), now "{newEmail} دیکھیں: اگر ہماری ای میل آئے تو تبدیلی کنفرم
  کرنے کے لیے اس کے مراحل پر عمل کریں۔ کنفرم ہونے تک آپ کا ای میل {email} ہی رہے گا۔ ہم نے اس درخواست کی اطلاع
  {email} پر بھی بھیجی ہے۔" (English: "Check {newEmail}: if an email from us arrives, follow its steps to confirm
  the change. Until it's confirmed, your email stays {email}. We also sent a notice about this request to
  {email}."). And the 16 new texts of the Google screens, "Google" in Latin letters and "آلات" for devices:
  `actionContinueWithGoogle` "Google کے ساتھ جاری رکھیں", `orSeparator` "یا", `errorGoogleFailed` "Google سائن
  اِن مکمل نہیں ہو سکا۔ دیکھیں کہ اس فون پر Google اکاؤنٹ موجود ہے، پھر دوبارہ کوشش کریں۔", `reauthGoogleBody`
  "آپ کی حفاظت کے لیے، اس Google اکاؤنٹ سے تصدیق کریں جس سے آپ سائن اِن کرتے ہیں۔", `actionConfirmWithGoogle`
  "Google سے تصدیق کریں", `reauthWrongGoogleAccount` "یہ وہ Google اکاؤنٹ نہیں جو اس اکاؤنٹ میں شامل ہے۔",
  `googleTitle` "Google سائن اِن", `googleAddBody` "اپنا Google اکاؤنٹ شامل کریں تاکہ آپ پاس ورڈ کے ساتھ ساتھ اس
  سے بھی سائن اِن کر سکیں۔ پہلے Google اکاؤنٹ منتخب کریں، پھر اپنے پاس ورڈ سے تصدیق کریں۔", `actionAddGoogle`
  "Google سائن اِن شامل کریں", `googleAdded` "Google سائن اِن شامل ہو گیا۔", `googleLinkedBody` "آپ Google اکاؤنٹ
  {google} سے سائن اِن کر سکتے ہیں۔", `actionRemoveGoogle` "Google سائن اِن ہٹائیں", `googleRemoveBody` "ہٹانے کے
  بعد آپ اپنی ای میل اور پاس ورڈ سے سائن اِن کریں گے، اور باقی تمام آلات سائن آؤٹ ہو جائیں گے۔",
  `googleRemoveNeedsPassword` "اس اکاؤنٹ میں سائن اِن کا واحد طریقہ Google ہے۔ اسے ہٹانے کے لیے پہلے پاس ورڈ
  شامل کریں۔", `googleRemoved` "Google سائن اِن ہٹا دیا گیا۔ باقی تمام آلات سائن آؤٹ ہو گئے۔",
  `errorGoogleLinkConflict` "یہ Google اکاؤنٹ شامل نہیں ہو سکتا: یہ پہلے ہی کسی دوسرے اکاؤنٹ میں سائن اِن کے لیے
  استعمال ہو رہا ہے، یا اس اکاؤنٹ میں Google سائن اِن پہلے سے شامل ہے۔". The gallery's outlined sample ("Google کے
  ساتھ جاری رکھیں") isn't shipped.
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 6): the 33 new texts of the database recovery, with "الگ رکھیں" for set
  aside, "بحال" for restore, "حذف" for delete and "کلید" for key (as in Phase 1's start-fresh texts and the
  2B2 emails): the buttons (`actionRestore`, `actionDelete`, `actionNotNow`), the error screen's two new buttons
  (`databaseErrorSignInToRestore`, now "الگ رکھیں اور سائن اِن کریں": see push 6c below; `databaseErrorSetAside`
  "الگ رکھا گیا ڈیٹا"), "Set aside and sign in" and its confirmation (`signInToRestore*`), the screen it opens
  (`restoreFromAccount*`; four of these texts were reworded in push 6b, see the next entry), the set-aside list (`setAside*`: the title, body, empty, the date and its unknown form, the five reasons,
  the size, no key, restore and delete with their confirmations, refused, the key unreadable, deleted, the list
  failing) and the sizes (`sizeKilobytes`, `sizeMegabytes`).
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 6b, the owner's push 6 review): four texts no longer promise books
  from the account, which can't come back before sync exists; the screens are named by their Urdu titles in
  the style the app already uses ("سیٹنگز، پھر اکاؤنٹ"): `restoreFromAccountSignedIn` "آپ کا اکاؤنٹ سائن اِن ہے۔
  کتابیں ابھی آپ کے اکاؤنٹ سے واپس نہیں آ سکتیں: اس کے لیے سنک چاہیے، جو بعد کی کسی اپ ڈیٹ میں آئے گا۔ جو آپ نے
  الگ رکھا وہ اسی فون پر، سیٹنگز، پھر الگ رکھا گیا ڈیٹا میں موجود ہے۔"; `restoreFromAccountBody` "جو ڈیٹا نہیں
  کھل سکا وہ اسی فون پر، سیٹنگز، پھر الگ رکھا گیا ڈیٹا میں الگ رکھا ہے۔ آپ اپنے اکاؤنٹ میں سائن اِن کر سکتے ہیں،
  لیکن کتابیں ابھی اس سے واپس نہیں آ سکتیں: اس کے لیے سنک چاہیے، جو بعد کی کسی اپ ڈیٹ میں آئے گا۔";
  `signInToRestoreBody` "ایپ خالی شروع ہو گی، اور اس فون کا ڈیٹا الگ رکھا رہے گا، حذف نہیں ہو گا۔ آپ اپنے اکاؤنٹ
  میں سائن اِن کر سکتے ہیں، لیکن کتابیں ابھی اس سے واپس نہیں آ سکتیں: اس کے لیے سنک چاہیے، جو بعد کی کسی اپ
  ڈیٹ میں آئے گا۔"; `restoreFromAccountTitle` "آپ کا ڈیٹا الگ رکھ دیا گیا ہے" (was "اپنے اکاؤنٹ سے بحال کریں").
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 6c, the owner's push 6b review): the error screen's button
  `databaseErrorSignInToRestore` is "الگ رکھیں اور سائن اِن کریں", the same words as its confirmation button
  `signInToRestoreConfirm` (was "بحال کرنے کے لیے سائن اِن کریں"; English "Set aside and sign in", was "Sign in
  to restore").
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 6d, the stop C fixes; the owner reads the Urdu screens at stop C2):
  - **"حذف" for delete and "تصدیق" for confirm** (the owner's words), in place of "ڈیلیٹ" and "کنفرم", in 22 texts,
    reworded where the noun needs it: `errorAuthAccountDeactivated`, `errorAuthEmailNotVerified`,
    `errorVerifyRequiresSignIn`, `verifyBannerTitle`, `verifyBannerBody`, `verifyLinkSent`, `linkVerifyTitle`,
    `linkVerifyDone`, `linkConfirmEmailTitle`, `linkConfirmEmailDone`, `accountEmailConfirmed`,
    `accountEmailNotConfirmed`, `actionDeleteAccount`, `accountDelete`, `accountGoogleUnproven`,
    `changePasswordGoogleWarning`, `changeEmailBody`, `changeEmailSent`, `deleteAccountNow`, `accountDeletedTitle`,
    `accountDeletedBody`, `accountDeletedNotYou`. A test keeps the old words out. The entries above quote some of
    these texts as they were.
  - The refused links (F3): `linkVerifyRefused` "یہ لنک ختم ہو چکا ہے یا پہلے استعمال ہو چکا ہے۔ اگر آپ کے ای میل ایڈریس
    کی تصدیق ابھی باقی ہے تو سائن اِن کریں اور سیٹنگز، پھر اکاؤنٹ سے نیا لنک منگوائیں۔"; `linkVerifyRefusedResend` "… نیا لنک
    منگوانے کے لیے لنک دوبارہ بھیجیں۔"; `linkResetRefused` "… نیا لنک منگوانے کے لیے پاس ورڈ بھول گئے استعمال کریں۔";
    `linkConfirmEmailRefused` "… اگر آپ کا ای میل ایڈریس نہیں بدلا تو سیٹنگز، پھر اکاؤنٹ سے دوبارہ شروع کریں۔";
    `linkRevertRefused` "یہ لنک ختم ہو چکا ہے یا پہلے استعمال ہو چکا ہے، اس لیے اس سے آپ کا پرانا ایڈریس واپس نہیں آ سکتا۔
    اگر آپ اسے پہلے استعمال کر چکے ہیں تو نیا پاس ورڈ بنانے کا لنک اپنے پرانے ان باکس میں دیکھیں۔"; `linkRestoreRefused` "…
    اگر آپ اپنا اکاؤنٹ پہلے ہی رکھ چکے ہیں تو سائن اِن کریں۔ ورنہ لنک دوبارہ منگوانے کے لیے پاس ورڈ بھول گئے استعمال
    کریں۔" ("…" is the first sentence of `linkVerifyRefused`).
  - `accountPasteLinkDetail` (F6) "ہماری ای میل کے اس لنک کے لیے جو ایپ میں نہیں کھلا", and `setAsideReasonStartFresh`
    (F9) "جب یہ کھل نہیں سکا".
- `mobile/l10n/app_ur.arb` (Phase 2, 2C push 7, the owner's stop C2 review): `actionRetryInMinutes` "{minutes} منٹ بعد
  دوبارہ کوشش کریں" (منٹ, like سیکنڈ, has one form after a number); `setAsideDeleteBodyNoKey` "یہ اس فون سے حذف ہو
  جائے گا۔ اس کے بعد یہ بحال نہیں ہو سکے گا۔" (the existing question without the key); `databaseErrorBodyUnexpected` now
  "… Google Play سے ایپ اپ ڈیٹ کریں، پھر دوبارہ کوشش کریں۔" (was "پلے اسٹور سے"). For screen readers, "بند کریں" is
  Flutter's own Urdu for "Close". The owner read the rest of 2C's screens at stop C2 ("2C stop C2 results").
- `mobile/l10n/app_ur.arb` (Phase 2, 2D push 3): the 35 new texts of onboarding, guest mode and the Settings rows,
  in 2C's style ("سائن اِن", "سیٹنگز", "بیک اپ"):
  - onboarding: `actionSkip` "چھوڑیں", `onboardingStep` "{total} میں سے مرحلہ {current}", `onboardingLanguageTitle`
    "اپنی زبان منتخب کریں", `onboardingCurrencyTitle` "آپ کی کرنسی", `onboardingCurrencyBody` "آپ کی رقمیں اسی
    کرنسی میں رکھی جائیں گی۔", `onboardingChangeCurrency` "کرنسی تبدیل کریں…", `numberFormatTitle` "نمبروں کا
    انداز", `numberGroupingSouthAsian` "لاکھ اور کروڑ", `numberGroupingInternational` "بین الاقوامی",
    `onboardingAccountTitle` "آپ کا اکاؤنٹ", `onboardingAccountBody` "جب تک آپ بیک اپ نہ کریں، آپ کا ڈیٹا اسی
    فون پر رہتا ہے۔", `onboardingStartWithoutAccount` "اکاؤنٹ کے بغیر شروع کریں", and `onboardingSignedInAs`
    (reworded by the owner, under "Urdu reviewed by the owner");
  - consent: `onboardingConsentTitle` "ایپ کو بہتر بنانے میں مدد کریں" (also the Settings row's title),
    `onboardingConsentQuestion` "کیا آپ استعمال کے گمنام اعداد و شمار شیئر کریں گے؟", `consentNeverIncluded`
    (the owner's wording, below), `onboardingConsentYes` "ہاں، شیئر کریں", `onboardingConsentNo` "نہیں، شکریہ",
    `onboardingCrashReportsOn` "خرابیاں ٹھیک کرنے کے لیے کریش رپورٹس آن ہیں؛ آپ انہیں سیٹنگز میں بند کر سکتے ہیں۔",
    `onboardingCrashReportsOff` "کریش رپورٹس بند ہیں؛ آپ انہیں سیٹنگز میں آن کر سکتے ہیں۔", `settingsShareUsage`
    "استعمال کے گمنام اعداد و شمار شیئر کریں۔" (its second sentence is the owner's, below);
  - the currency list: `currencyPickerTitle` "کرنسی منتخب کریں", `currencyPickerSearch` "نام یا کوڈ سے تلاش کریں",
    `currencyPickerNone` "کوئی کرنسی نہیں ملی", and the eight names (owner's answer 7): `currencyNamePkr` "پاکستانی
    روپیہ", `currencyNameUsd` "امریکی ڈالر", `currencyNameEur` "یورو", `currencyNameGbp` "برطانوی پاؤنڈ",
    `currencyNameAed` "متحدہ عرب امارات کا درہم", `currencyNameSar` "سعودی ریال", `currencyNameCny` "چینی یوآن",
    `currencyNameInr` "بھارتی روپیہ";
  - guest mode: `guestNotBackedUp` "بیک اپ نہیں ہوا", `guestBackupTitle` "آپ کا ڈیٹا صرف اسی فون پر ہے",
    `guestBackupBody` "اگر یہ فون گم یا ری سیٹ ہو جائے تو ڈیٹا ختم ہو جائے گا۔ بیک اپ کے لیے اکاؤنٹ بنائیں یا
    سائن اِن کریں۔".
- `mobile/l10n/app_ur.arb` (Phase 2, 2D push 5): `actionDismiss` "ہٹائیں" (the tooltip that hides a notice) and
  `maintenanceDefault` "ہمارے سرور پر دیکھ بھال کا کام جاری ہے۔ اس فون پر سب کچھ کام کرتا رہے گا؛ سائن اِن اور بیک
  اپ بعد میں دوبارہ چلیں گے۔" (the maintenance banner's own text).
- PLAN §6.9: Urdu names for the 44 seeded categories (ship in Phase 4).
- PLAN §6.10: Urdu quick-text keywords (ship in Phase 4).
- `mobile/l10n/app_ur.arb` (Phase 1, step 13.2): hidden amount, keypad key labels, pending and
  receipt badges, over budget, pace marker, loading, try again, and the five sync states with the
  plural for waiting changes. The dev-only gallery's Urdu sample text isn't shipped.
- `mobile/l10n/app_ur.arb` (Phase 1, after step 12): the data error screen (title, body, Try again,
  still failing, Start fresh, its confirmation, Cancel).
- `mobile/l10n/app_ur.arb` (Phase 1 review fixes and the second review, 2026-12-05): the rewritten
  start-fresh title and body (`databaseStartFreshTitle`, `databaseStartFreshBody`: the data stays on
  the phone, set aside, not deleted), the error bodies for a temporary failure, a full disk, a damaged
  file and an unexpected error (`databaseErrorBodyTemporary`, `databaseErrorBodyDiskFull`,
  `databaseErrorBodyDamaged`, `databaseErrorBodyUnexpected`: update from the Play Store), and the app
  start error (`appStartErrorTitle`, `appStartErrorBody`, `appStartErrorRetryFailed`).
- `mobile/l10n/app_ur.arb` (Phase 1, step 11): navigation (ہوم، لین دین، شامل کریں، رپورٹس، مزید, from the
  design preview), the add-transaction title, close, the empty state, the language and crash-report
  settings, and the forced-update screen. The app name بجٹ ٹریکر is a placeholder like the English one.
- PLAN §12.1: the direction names (Sukoon, Siyahi, Bahaar). These are design labels only and aren't
  shipped.
- `docs/design/visual-directions.html`: preview-only strings for the Home and Add transaction screens
  (navigation, net worth, budget, bills and entry labels; the `T.ur` table in the file). They become the
  first draft for the Phase 1–5 ARB files, where they'll be listed again.

## Urdu reviewed by the owner

- `mobile/l10n/app_ur.arb` (Phase 2, 2D), **worded by the owner on 2026-12-19** (in 2D push 4):
  `onboardingSignedInAs` "آپ {email} سے سائن اِن ہیں"; `consentNeverIncluded` "رقم، نوٹ، نام یا پیغامات کبھی
  شامل نہیں ہوتے۔" ("نوٹس" read as "notices"), and the same sentence after `settingsShareUsage`'s first one. The
  other 2D strings still wait, under "Machine-drafted Urdu awaiting native review".
- `backend/src/Kitaab.Infrastructure/Email/Templates/ur.json` (Phase 2, 2A), **reviewed by the owner on
  2026-12-07**: all six account emails (verify, already registered, password-reset link, finish sign-up,
  new sign-in with its "آلے کا نام" label, password was reset), subjects and bodies, including the five
  rewordings made in the 2A close-out ("2A close-out" under the resume point). CI still saves every
  rendered email (English and Urdu) as the run's "emails" artifact.

## Development phone and reference device

**Development phone** (owner, 2026-12-05): the owner's Redmi Note 11, connected over USB debugging.
It is **not** the SPEC §15 reference device: SPEC §15 and ADR-0016 stay as they are (the owner's
low-end phone with 2–4 GB). Its numbers are **optimistic** for the phones the app is designed for: they
set the trend between phases, not the verdict. Read over adb on 2026-12-05:

| Item | Value |
|---|---|
| Model | **Redmi Note 11** (Xiaomi `2201117TG`, device `spes`, product `spes_global`) |
| Android | **13 (API 33)**, HyperOS 1.0 (`OS1.0.8.0.TGCMIXM`, MIUI `V816`), security patch 2024-10-01 |
| SoC | Qualcomm Snapdragon 680 (`SM6225`, platform `bengal`) |
| RAM | **6 GB** (`MemTotal` 5,789,436 kB; 2.1 GB available when read). Not a low-RAM build (`ro.config.low_ram` unset). Dalvik heap growth limit 256 MB |
| ABIs | `arm64-v8a`, `armeabi-v7a`, `armeabi` (`zygote64_32`: runs 32-bit apps) |
| Screen | 1080 × 2400 px at 440 dpi, about 393 × 873 dp |
| Page size | 4 KB |
| Storage | `/data` 102 GB, 6.1 GB free (94% used) |

- **Why optimistic**: 6 GB of RAM, so Android never squeezes the app, a faster SoC than 1–2 GB phones,
  and a 1080p screen (Graphics grows with the pixels; ADR-0027 draft measures at 720 × 1600 too).
- **The reference device (2–4 GB) is still to come**: a 2–4 GB phone must run the before-release checks
  (see "Unverified items"). Its model is recorded here when there is one.
- **32-bit ARM can be checked on the development phone**: `adb install --abi armeabi-v7a` installs the 32-bit libraries
  from the universal APK, so armeabi-v7a runs on real hardware without a borrowed phone (ADR-0026).
- **No emulators for now** (owner, 2026-12-05; ADR-0026 amendment). The API 24 / 1 GB and API 36 /
  2 GB measurements are done before release, on a borrowed old phone or on emulators then.

## Development machine (checked 2026-12-02)

| Item | Status |
|---|---|
| OS | Windows "10 Pro", build **21996.1** (2021 pre-release "Dev" build). **Kept** (owner, 2026-12-02); no upgrade for now. Docker Desktop and WSL 2 support on this build is unverified (PLAN R16) |
| RAM / disk | 15.4 GB RAM; C: about 135 GB free; E: about 18 GB free. The repo **stays on E:** at `E:\C Work\GitHub\Budget-Tracker`, a path with a space. Keep SDKs, Gradle, pub, NuGet and Docker data in their default C: locations, so E: holds only the repo and its build outputs. **Exception**: the Flutter SDK is at `E:\FLutterSDK\flutter` (owner, 2026-12-02; about 2.4 GB of engine cache). E: had 17 GB free afterwards |
| Git | 2.56.0 ✓ (`core.longpaths true` set) |
| Flutter | 3.50.1 stable, Dart 3.14.0 ✓ at `E:\FLutterSDK\flutter`; analytics off |
| .NET SDK | 10.0.401 ✓ (update to the latest 10.0.4xx patch); 11.0.100 is also installed, so the repo pins 10.0 with `global.json` |
| Node.js | v26.12.0 (not required) |
| Python | Not installed (not required) |
| Android (checked 2026-12-05) | Android Studio installed (owner). SDK at `C:\Users\Junaid\AppData\Local\Android\sdk` (`ANDROID_HOME` not set; Flutter finds it). platform-tools 37.0.3 (adb 1.0.41), build-tools 36.0.0, platforms android-36 and android-37.0, NDK 28.2.13676358 (Flutter 3.50.1's `ndkVersion`), cmdline-tools 24.0 in `cmdline-tools/latest`. Licenses accepted. JDK: Android Studio's JBR, OpenJDK 25.0.4.1 (none on PATH). Emulator 37.3.10 and an API 37 image with a `Medium_Phone` AVD came with Android Studio; unused. **`sdkmanager` is now a wrapper around the "Android CLI"** (`cmdline-tools/latest/bin/android.exe`): its `.bat` lets cmd split arguments at `;`, so install with `android.exe --no-metrics sdk install platforms/android-36 ndk/28.2.13676358` (slash names), with `JAVA_HOME` set to the JBR |
| Android build (2026-12-05) | The first Gradle build **downloaded two SDK packages by itself**, without asking (AGP's automatic download; CI does the same): **Android SDK Platform 35** (a plugin compiles against 35) and **CMake 3.22.1** (`jni` 1.2.1, a transitive dependency, builds C code). Reported to the owner, who approved keeping both (2026-12-05). **`kotlin.incremental=false`** in `mobile/android/gradle.properties`: Kotlin's incremental compiler fails ("Could not close incremental caches") when plugin sources (pub cache on C:) and the build (E:) are on different drives. A first build takes about 10 minutes, later ones 6. adb isn't on PATH: `C:\Users\Junaid\AppData\Local\Android\sdk\platform-tools\adb.exe`. `check_manifest_reach.sh` needs `AAPT2=…\build-tools\36.0.0\aapt2.exe` |
| Device runs | **`flutter drive` uninstalls the dev app when it ends**, with its data (its UID changed between runs), so keep nothing in the dev flavor. The font benchmark needs `--no-dds`. On the Redmi, MIUI refuses settings changes over adb (`settings put global stay_on_while_plugged_in`, `wm size`, `wm density`: `WRITE_SECURE_SETTINGS`) unless **"USB debugging (Security settings)"** is on in Developer options, and the toggle takes effect only after `adb kill-server`. The owner turned it on on 2026-12-05 for the 720p runs; Claude finished with the phone the same day, so it can stay off until the next `memory_check.ps1` run. `stay_on_while_plugged_in` was never changed (it reads 0). `wm size` and `wm density` were reset after every run (the script's exit trap) and read 1080x2400 at 440 with no override afterwards. MIUI once switched USB debugging off after a disconnect, and once asked to authorize the PC again |
| Missing | GitHub CLI, Docker Desktop (WSL 2), WSL status unknown. The Visual Studio C++ workload (Windows desktop builds only; not needed) |

### After the Windows reinstall (checked 2026-12-12, start of 2C)

The owner reinstalled Windows (now Windows 11 Pro, build 26300). Everything on C: went; the repo, the Flutter SDK
and `infra/.env` are on E: and survived. **The Windows user folder is now `C:\Users\jak78`** (it was
`C:\Users\Junaid`), so older paths in this file that name `C:\Users\Junaid\…` mean `%USERPROFILE%` now.

| Item | Found (read-only check) | To do |
|---|---|---|
| Flutter | 3.50.1 / Dart 3.14.0 at `E:\FLutterSDK\flutter` (the pin) but **not on PATH**; its git repo reads as "dubious ownership" (a new user SID) | owner: `git config --global --add safe.directory E:/FLutterSDK/flutter`, add `E:\FLutterSDK\flutter\bin` to the user PATH, analytics off again. **Done** (owner, 2026-12-13): `flutter` resolves to `E:\FLutterSDK\flutter\bin\flutter.bat`; `flutter doctor -v`: Flutter 3.50.1, the Android toolchain green; only the Visual Studio C++ workload is flagged (Windows desktop builds; not needed) |
| Android Studio | 2026.2.3, `C:\Program Files\Android\Android Studio`; JBR OpenJDK 25.0.4.1 (as before) | — |
| Android SDK | `%LOCALAPPDATA%\Android\Sdk`: platform-tools 37.0.3, build-tools 36.0.0, platform android-37.0, emulator. **Missing: platform android-36, NDK 28.2.13676358, cmdline-tools** | owner: SDK Manager, then `flutter doctor --android-licenses`. **Done** (owner, 2026-12-13): platforms **android-35 and android-36** (checked with `ls` on 2026-12-13; android-36 from the setup, android-35 from the automatic download below; **android-37.0, present before the setup, was removed during it**), build-tools 36.0.0, NDK 28.2.13676358, cmdline-tools `latest`, all licenses accepted. The first Gradle build (2026-12-13) again **downloaded Android SDK Platform 35 and CMake 3.22.1 by itself** (AGP's automatic download; both approved by the owner on 2026-12-05) |
| `mobile/android/local.properties` | still names `C:\Users\Junaid\…\sdk` (git-ignored) | rewritten by the first `flutter` build: **done** (2026-12-13), `sdk.dir` now `C:\Users\jak78\AppData\Local\Android\sdk` |
| Debug keystore | **none**: the old one was lost, so the old dev build on the phone can't be updated | created by the first debug-signed build; **SHA-1 recorded here** (2C stop A); the owner keeps a copy outside the repo; the phone's old app uninstalled once. **Done** (2026-12-13): created by `flutter build apk --debug --flavor dev` (`assembleDevDebug`, 997 s, the first build after the reinstall) at `%USERPROFILE%\.android\debug.keystore`; the APK's signer (`apksigner verify --print-certs`) matches it; the old dev app was uninstalled by the owner. The keystore isn't copied, moved or committed by Claude: the owner backs it up outside the repo |
| Phone | adb works by full path, no device attached; the PC's adb key is new | owner: USB debugging and "Install via USB" on, accept the new fingerprint. **Done** (2026-12-13): `adb devices -l` lists `88594fbf` as `device` (`2201117TG`, `spes_global`), Android 13 (API 33) |
| Docker Desktop | running; engine 29.10.1, about 5.8 GiB (the 6 GB cap holds); `infra/.env` present | — |
| .NET | SDKs 10.0.405 and 11.0.101 (`global.json` resolves to 10.0.405); **user secrets gone**, local tools cache gone | only for `dotnet run` outside Docker: the three `admin generate-*` commands, `dotnet tool restore` |
| gh | 2.106.1, signed in (read-only token, keyring) | — |
| Perl | Git's (`C:\Program Files\Git\usr\bin\perl.exe`), found from Bash | — |

**Debug key** (2C stop A, 2026-12-13; not secrets, read with the JBR's `keytool -list -v`, alias `androiddebugkey`; the Google Android dev client for `com.example.kitaab.dev` uses the SHA-1):
- **SHA-1** `86:99:64:BA:CE:F5:AB:B8:79:14:6E:7F:EB:F9:56:DE:A4:A5:30:8E`
- SHA-256 `06:39:11:F1:8B:E1:E4:1A:40:BB:06:C7:AF:D7:A9:24:C6:97:0D:C9:46:29:72:D9:A5:68:C0:49:B7:E8:E8:FA`

If the keystore is lost again, these change and the Android OAuth client needs the new SHA-1 (2C plan, R10).

## Setup required from the owner

See PLAN §20 for the full timeline with costs. The steps for Phase 1 are under "Resume point" above.

- **Before 2C: the Google dev OAuth clients** (Phase 2 plan): in Google Cloud, a web client (its ID is
  the server's `Google:WebClientId` and the app's server client ID) and an Android client for the dev
  package and the debug key's SHA-1 (`Google:AndroidClientIds`). Neither is a secret. Locally they go
  into `infra/.env` (`GOOGLE_WEB_CLIENT_ID`, `GOOGLE_ANDROID_CLIENT_ID`) or user secrets. Until then,
  Google sign-in answers 503 `auth_provider_unavailable`. **2C** (2026-12-12): for `com.example.kitaab.dev`
  and the **new** debug key's SHA-1 (ADR-0016 amendment), after the setup in "After the Windows reinstall";
  the steps are in the 2C plan ("Google OAuth clients"). The app's copy of the web client ID goes into
  `mobile/config/dev.json` (`GOOGLE_SERVER_CLIENT_ID`). Needed at 2C stop B. **Done** (2026-12-14, stop B).
- **2D stop A: the PostHog project key** (`phc_…`; public, it ships in the app). The project is set up (owner,
  2026-12-18; "2D plan"). The key goes into `mobile/config/dev.json` as `POSTHOG_PROJECT_KEY`; staging and prod
  stay empty until Phase 4. Never needed: a personal API key (`phx_…`) or anything under "Project secret API keys".
  **Done** (2026-12-19, stop A): in `dev.json`; staging and prod empty.
- **Before Phase 3's first Play upload**: the app name, the domain and the real application ID (hard
  deadline, ADR-0016 amendment); the Google clients are then replaced.

## Unverified items

- **Stop C2, a short phone check** (2C push 6d's fixes, and the integration tests changed there): **done** on 2026-12-16,
  see "2C stop C2 results". Not noted there: what TalkBack says for each part of the re-auth sheet (the owner passed
  the check and reported only "Cancel"). Since push 7 a test checks every label on it and on Sign in, in both languages.
- **Push 7's changes on the phone**: not seen there, only in tests and goldens: the Urdu "AM"/"PM", the countdown in
  minutes, the delete question without a key, and TalkBack saying "Close" behind a sheet. A look at them fits 2D's
  phone check: **planned at 2D stop B**, step 8.
- **Email links on the phone** (2C push 3; **done at stop C**, 2026-12-15; "Add links" isn't offered, R5; findings F3, F4 and F6 fixed and checked at stop C2): with compose and
  `tool/dev_phone.ps1`, a link from Mailpit opens its screen (through "Add links" in App info → Open by default
  for the dev filters, which may not be offered on HyperOS: risk R5; or `adb shell am start -W -a
  android.intent.action.VIEW -d '<link>' com.example.kitaab.dev`); then back, rotating, and reopening from
  Recents don't bring the link back (`MainActivity` drops the intent's data); a pasted link that succeeds
  leaves the clipboard empty, and one that fails leaves it. Tests cover the router side for both the whole URL
  and the path-only form, at a cold start and while running; the Kotlin side is checked only on the phone.
- **Re-auth and the account actions on the phone** (2C push 4; **done at stop C**, 2026-12-15, and stop C2; findings F5 (fixed) and F10 (accepted)): with compose and
  `tool/dev_phone.ps1`, in English and Urdu: change password with a wrong password (only "isn't right", no
  count), then five wrong ones (this phone signs out); a password change on an account with a Google sign-in
  for another address (the warning before, the removal after; needs push 5's Google); change email, then the
  link from Mailpit and the revert; delete account (the deleted-account screen, then Sign in refused as
  deleted, then Forgot password resends "Keep my account"); Delete account in Airplane mode (the offline
  message, nothing sent). Widget tests and the `api` test against compose cover each, but not the real
  keyboard, the sheet over the system bars, or TalkBack.
- **Google on the phone** (2C push 5; **done**: in English at stop C, in Urdu at stop C2). **Verified on 2026-12-14** (stop B): a real
  Continue with Google on the phone `88594fbf` (dev app, Create account) made the account and signed in, and
  Credential Manager's token passed the server's `azp` check: the API log shows two Google sign-ins (10:20:47
  and 10:23:33 UTC, both 200) and one sign-out (10:21:38, 204), with no "Google ID token rejected" line; the
  other `/v1/auth/google` line in the log is the signing-key fetch inside the first request. Sign-out reaching
  Google isn't a phone check (owner, push 5 review): `google_sign_in_android` 7.2.20's `authenticate()` always
  uses the button flow (`useButtonFlow: true`, `lib/google_sign_in_android.dart` lines 84–94;
  `GetSignInWithGoogleOption` in `GoogleSignInPlugin.kt` line 175), so Google's sheet appears on every
  sign-in anyway; a unit test checks instead that sign-out sets the plugin up when this run hasn't (a Google
  sign-in from before the app started) and calls its `signOut()` (`clearCredentialState`). Still to check, in
  English and Urdu: Add Google and Remove Google from Settings › Account; Confirm with Google in the re-auth sheet (and another Google account
  refused); Google with an address that already has a password account (`auth_link_requires_sign_in`); the
  password change with the Google warning and the removal text (push 4's item above). **Without Google Play
  services, or with an unusable version** (not testable on this phone): read from `google_sign_in_android`
  7.2.20's source, Credential Manager reports a provider-configuration or "unsupported" failure, which the
  plugin maps to `providerConfigurationError`; the app shows "Google sign-in isn't available right now. Please
  try again later." under the Google button, and email and password stay on the screen (ADR-0030).
- **The database recovery on the phone** (2C push 6; **done at stop C**, 2026-12-15, with Phase 1's start-fresh item below; finding F9),
  in English and Urdu, on the dev app with throwaway data, through `adb shell run-as com.example.kitaab.dev`
  (a normal phone can't make the key unreadable): (1) with the app stopped, copy `files/db/kitaab.db` aside, then overwrite its first
  bytes; the next start shows the error screen (`keyMismatch`: a damaged header looks like a wrong key).
  (2) "Set aside and sign in": the confirmation, then the screen "Your data is set aside" (an archive icon),
  Sign in, Home on an empty database; the button's longer label fits on the error screen in both languages.
  (3) Settings shows "Set-aside data"; restoring the damaged file is refused (its key doesn't open it). (4) Copy
  the healthy copy over the set-aside file's name; Restore now restarts the app on it (the language saved in
  it comes back), and the empty database is set aside as "replaced". (5) Delete that one: gone from the list,
  and `database-keys.json` no longer names it or its key. (6) Overwrite `database-keys.json`; the next start
  rebuilds it and leaves a `database-keys.json.damaged-*` copy. Host tests cover every step and kill point;
  the renames on the phone's f2fs, the Keystore listing (`readAll`) and the restart with real plugins are
  checked only there.
- **Golden images** (step 13.3): made by the Update goldens workflow on PR #3 and committed by the bot
  (`da4e9ae`, 128 images); the owner pulled them. Still to see: `goldens` passing against them on the
  next `mobile` run. The local route, `tool/update_goldens.ps1`, has been the usual one since 2C (Docker Desktop, 2026-12-12).
  Claude's look at a sample (2026-12-04; data error, forced update, Home and More in Urdu RTL 2× and
  dark, the transaction row, AmountText, the keypad): Inter and Nastaliq render with no empty boxes,
  RTL mirrors, nothing overflows. At 2× the long Urdu screens run past the fold and scroll as
  designed. Three findings, fixed on the owner's instruction (2026-12-04), each with widget tests:
  the screens showed Flutter's DEBUG banner (both MaterialApps now turn it off); AmountText's kind
  icon was too small to back up the color (after the owner's second round, 2026-12-05: the amount's
  font size at the user's text size, at least 16 px); and the transaction row's amount shrank (it
  now takes its natural width, or its own end-aligned line, at every text size; see "Amounts never
  shrink" under Carried forward). `goldens` passed against the bot's images on the second run, and
  the images with these fixes were made in `9e54cbe` and passed (2026-12-05). The owner's review of
  them found two more, fixed at stop point 2: the gallery's paisa sample was red with the expense
  icon but had no minus sign, and the paperclip and Pending clock icons didn't grow with the text.
  Their new images come from the next `update-goldens` run.
- **The label trigger and the guarded push** (`HEAD:refs/heads/<branch>`, rejected if the branch moved)
  worked on PR #3. The rejected-push case (the branch moved) hasn't happened yet.
- **The Update goldens artifact check's symlink rule** wasn't exercised here (Git Bash can't make real
  symlinks); the other cases were tested locally against fake artifacts.

- **Phase 1 review fixes, not verifiable on this PC** (2026-12-05; updated 2026-12-06 after PR #6):
  - **Verified in CI** (2026-12-06): the Testcontainers tests (16 skip on this PC without Docker),
    including `EfRemoteConfigStoreTests` on the new `RemoteConfigCache` constructor, and `docker
    compose up`. `backend.yml` runs them in its build job ("Integration tests" with
    `KITAAB_API_IMAGE`, then "docker compose up, with the migrations and the API"), and there they
    can't skip: GitHub sets `CI=true`, so `DockerGate.RequireDocker` never skips, the image test
    throws instead of skipping when `KITAAB_API_IMAGE` is missing, and the compose step fails the job
    (bash `-e`) unless every service is healthy and `/v1/config` answers. Both pull request #6 and the
    push of `eb54c6e` touched `backend/`, so "Changed areas" ran Backend (`ci_changes.sh` on
    `450ed31..eb54c6e` gives `backend=true mobile=true`), and "CI result" passed on CI #3. They
    also run on this PC since Docker Desktop was installed (2026-12-12).
  - **Verified in CI** (2026-12-06): the goldens. The bot's commit `7a1f26a` added exactly the 40 new
    images (five screen sets of 8) and changed no existing one, so the 8 `data_error` images are
    unchanged; "Mobile / Goldens (Linux only)" passed against them on CI #3.
  - **Verified on GitHub** (2026-12-06): `ci.yml`'s area detection and "CI result". On PR #6 and on
    `eb54c6e` "Changed areas" selected both areas, Backend and Mobile ran, and "CI result" passed; it
    is now a required check. **Verified on GitHub** (owner, 2026-12-06): PR #7, a docs-only change,
    skipped Backend and Mobile, and "CI result" passed.
  - `ci.yml`'s concurrency: a new push to a pull request cancels its older run; two quick pushes to
    `main` both run to the end. Not seen yet.
  - Start fresh on the development phone: new Keystore entries under the new names, the read-back,
    the renames on the phone's file system, and `database-keys.json` in `db/` (the backup rules test
    already covers the folder). **Done at 2C stop C** (2026-12-15), with
    "The database recovery on the phone" above.
- **A real Keystore failure** (owner, after step 12): the unreadable-key path is tested with a mocked
  plugin only. **A normal start reads the key on the phone** (checked 2026-12-05: the owner switched to
  Urdu, restarted, and it stayed Urdu; the spike reads the Keystore in 0.9 ms). Still open: if a device
  that loses its Keystore key after an OS update can be found, that it shows the data error screen and
  keeps the file.
- **Remote config and the forced update against a real API on a phone** (stop point 2; taken by 2C, **done
  at stop C and stop C2**, the offline block included: F1): the app was checked offline only: it opens normally in Airplane mode. **Since 2C push 2 the phone
  reaches the API** (2026-12-13: `tool/dev_phone.ps1` set up `adb reverse` and `/health/ready` answered 200
  through the phone `88594fbf`), and `config/dev.json` points at `http://localhost:8080`. Still to do: compose
  with `--profile api`, `tool/dev_phone.ps1`, `flutter run --flavor dev --dart-define-from-file=config/dev.json`,
  see `/v1/config` arrive, and a forced update show when `minSupportedVersion` in the Android versions entry of
  `admin.remote_config` is raised above 0.1.0, then lift when it's lowered.

- **The memory budget on a device** (Phase 1 step 11.5, ADR-0026, ADR-0027): **verified on the
  development phone** (2026-12-05, at 2C stop C: 99, 200.2, 246 and 24.5 MiB, and at stop C2: 104, 196.5, 251 and 25.2 MiB) with the accepted method: Home 92.8 MiB (budget 110), scenario
  194.8 MiB PSS and 242 MiB RSS (alarms 210 and 265), Dart heap 22.9 MiB (budget 40, measured through
  the VM service, no DevTools needed). These numbers are optimistic (6 GB phone); the real check is the
  before-release item below.
- **Android 7.0 (API 24) and 1–2 GB RAM, before release** (owner, 2026-12-05; ADR-0026 amendment: no
  emulators for now). Due in Phase 7, on a borrowed old phone or on emulators then:
  - the app installs, starts and runs on Android 7.0 (API 24), the minSdk floor
  - `tool/memory_check.ps1` within the PLAN §3.4 budget on a 1 GB phone (Android 7.0), and on a 2 GB
    phone with a current Android version (16)
  - TLS from Android 7.0 to every endpoint we use: the API, Sentry and PostHog (R20)
  - the encrypted database's open time on the 1 GB phone (ADR-0002)
  - the Urdu font benchmark (`integration_test/urdu_font_benchmark_test.dart`) on the low-end phone;
    if its 90th percentile is over 16 ms, dense screens switch to Naskh (ADR-0015)
  - **a 2–4 GB phone, the SPEC §15 reference device** (owner, 2026-12-05): the §15 performance targets
    and `tool/memory_check.ps1` on the release build; the development phone's numbers are optimistic
  - until then, every phase measures on the development phone only (optimistic)

- **Native crash events checked for PII** (owner, after step 11): once the DSN exists, force a native
  Android crash and an ANR in the dev build, and check the events in Sentry carry no user, IP address,
  screenshot, view hierarchy or personal breadcrumbs. Expect a random installation ID in `user.id`, which
  the Android SDK adds by itself (to be confirmed); decide then whether it's acceptable.
- **Crash reports reach Sentry** (Phase 1 step 11.4): no Sentry project or DSN exists yet (PLAN §20:
  optional until staging). Check when the DSN is set: a test crash from the dev build arrives in the
  EU project, scrubbed as described in PROGRESS step 11.4, and turning the setting off stops reports.

PLAN §21.2 lists everything that couldn't be verified in Phase 0, and the phase in which each gets
checked. Verified during the review (2026-12-02):
- `aspnet:10.0-noble-chiseled-extra` tags exist on MCR (`resolute` variants exist too).
- FTS5 `contentless_delete=1` semantics, from the SQLite documentation.
- local_auth 3.0.2 `authenticate` has no credential-only mode.
- flutter_image_compress defaults: `autoCorrectionAngle: true`, `keepExif: false`.

## Log

- **2026-12-19** (2D push 5, branch `phase-2-app-onboarding`)
  - MCR digests at the start: aspnet `d423e62c…` as pinned, SDK `75e4e163…`: unchanged, nothing pinned.
  - The device test and `memory_check.ps1` (`03c5164`); entitlements, the maintenance banner and the notices
    (`6f2c4fe`): "2D progress" row 5, "2D push 5".
  - **Found in the goldens, fixed before committing**: on the sign-in screen the maintenance banner sat outside any
    `Material` (Flutter's red text with yellow underlines); `MaintenanceFrame` now paints its own, and a widget
    test checks it.
  - Checks: format and analyze clean (again after the Docker golden runs and `flutter pub get`); build_runner and
    gen-l10n current; `flutter test --coverage --exclude-tags golden` 1,195 passed (14 skipped); coverage gate 99.7%
    of 357 lines; goldens rendered in Docker (560) and the dry run. **`--tags api` against compose** (`--profile
    api`): 10 passed, with `GET /v1/entitlements`; compose down afterwards. The memory parser test 8/0 in Windows
    PowerShell (the `pwsh` image didn't finish downloading in 15 minutes, so the Linux run is CI's); invisible
    characters OK (542 files) and its tests 20/0; `ci_changes` 22/0; `check_scripts_test` 52/0 and `ci_tools_test`
    11/0 in an `ubuntu:24.04` container. No backend change, so no backend Docker checks. The device test and
    `memory_check.ps1` run at stop B.

- **2026-12-19** (2D push 4, branch `phase-2-app-onboarding`)
  - MCR digests at the start: aspnet `d423e62c…` as pinned, SDK `75e4e163…`: unchanged, nothing pinned.
  - Stop A: the PostHog project key in `config/dev.json` (`6b0ed1b`); the owner's Urdu fixes (`f15d33a`); the
    analytics client and its wiring (`f7a9c3a`): "2D progress" row 4, "2D push 4".
  - Checks: format and analyze clean (again after the Docker golden run and `flutter pub get`); build_runner and
    gen-l10n current; `flutter test --coverage --exclude-tags golden` 1,152 passed (13 skipped); coverage gate 99.7%
    of 354 lines; goldens rendered in Docker (536; the 14 RTL images with the reworded Urdu changed) and the dry run.
    **`--tags api` against compose** (`--profile api`, a fresh api container): 9 passed; compose down afterwards.
    **gitleaks 8.30.1** (CI's version, in its image): it reported the dev key under `generic-api-key` before
    `.gitleaks.toml`; with it, the history (301 commits) is clean, and a `phx_…` value in a config or a `phc_…` value
    elsewhere is still reported. Invisible characters OK (520 files) and its tests 20/0; `ci_changes` 22/0;
    `check_scripts_test` 52/0 and `ci_tools_test` 11/0 in an `ubuntu:24.04` container. No backend change, so no
    backend Docker checks.

- **2026-12-19** (2D push 3, branch `phase-2-app-onboarding`)
  - MCR digests at the start: aspnet `d423e62c…` as pinned, SDK `75e4e163…`: unchanged, nothing pinned.
  - Onboarding, the guard, guest mode and the Settings rows (`0b85871`), the Transactions label (`0e33534`),
    Lucide's close icon (`317fc44`) and the goldens (`d5394db`): "2D progress" row 3, "2D push 3".
  - Checks: format and analyze clean (after the Docker golden run, `flutter pub get` again: the container's
    `pub get` rewrites `.dart_tool/package_config.json` with its own paths); build_runner and gen-l10n current;
    `flutter test` 1,082 passed (549 skipped: the Linux-only goldens and the `api` tests); coverage gate 99.7% of
    354 lines; goldens rendered in Docker (536: 80 new for the 10 new screens, 16 for the two new components; the
    rest changed where the nav bar shows English, plus Settings' new rows), and the dry run. **`--tags api` against
    compose** (`--profile api`, a fresh api container): 9 passed, the guest allow-list in the device stack; compose
    down afterwards. Invisible characters OK (506 files) and its tests 20/0; `ci_changes` 22/0; `check_scripts_test`
    52/0 and `ci_tools_test` 11/0 in an `ubuntu:24.04` container. No backend change, so no backend Docker checks.

- **2026-12-19** (2D push 2, branch `phase-2-app-onboarding`)
  - MCR digests at the start: aspnet `d423e62c…` as pinned, SDK `75e4e163…`: unchanged, nothing pinned.
  - PR #25 (`build/deps-2026-12b`): security and CI read with `gh` and reported; the owner holds it until #18's
    phone check at stop B.
  - Drift schema 2 and the local data ("2D progress" row 2, "2D push 2"). `make-migrations` wrote
    `drift_schema_v2.json`, `app_database.steps.dart` and the generated schema helpers (which now carry row
    classes, used by the new data test).
  - Checks: format and analyze clean; `flutter test` 1,015 passed (452 skipped: the Linux-only goldens and the
    usual 12); coverage gate 99.7% of 354 lines; goldens rendered in Docker came out byte-identical (only the two
    golden test sources changed); the dry run passed. Invisible characters OK (487 files) and its tests 20/0; `ci_changes` 22/0; `check_scripts_test` 52/0 and `ci_tools_test` 11/0 in an `ubuntu:24.04` container (Git Bash has no `unzip`). No backend change, so no backend Docker checks; the auth layer
    is unchanged, so no `--tags api` run.

- **2026-12-18** (2D push 1, branch `phase-2-app-onboarding` from `main` at `4b35b53`)
  - **The start**: `main` was pulled (PR #22 merged; CI #62 and security #81 green). MCR digests at the start:
    aspnet `d423e62c…` as pinned, SDK `75e4e163…`, both as recorded earlier today, so nothing gets pinned.
  - **The 2D plan**: written in plan mode and approved by the owner with nine answers and three additions ("2D
    plan").
  - **Facts checked before choosing** (pub.dev, posthog.com, Maven Central, NuGet, the AWS SDK's releases):
    - `posthog_flutter` 6.5.1 and its Android libraries;
    - PostHog's capture v1 and legacy APIs;
    - why AWSSDK.S3 jumped to 4.1.100.1.

    The findings are under "2D plan".
  - **Docs**:
    - ADR-0004 amendment (the old decision kept as written);
    - PLAN §4.3 (the `posthog_flutter` row "Not used (2D)");
    - PLAN §14.1 (the project, the transport and its fallback, the `lib/` scan test as the CI rule, retention
      verified);
    - PLAN §19 Phase 2 items 6 and 9, Phase 3 item 5 and Phase 4 item 12;
    - PLAN §20 (the 2D row, and Phase 4's PostHog projects) and §21.2;
    - this file: the resume point, "2D plan", "2D progress", setup, the ADR list.

- **2026-12-18** (the Dependabot updates, branch `build/deps-2026-12` from `main` at `12f0c36`)
  - MCR digests at the start and before the push: aspnet `d423e62c…` as pinned; **the SDK changed** to `75e4e163…`
    (pinned `8e275ae1…`), which pins nothing (resume point).
  - Commits: `4ddac61` (docs: PLAN §4.2 and PROGRESS's list had fallen behind `main`: Scalar.AspNetCore 3.4.3,
    Serilog.Formatting.Compact 3.1.0, AWSSDK.S3 4.1.4, xunit.v3 4.0.4, Serilog 4.4.2), then one `build(deps)` commit per
    PR at its exact versions and digests: #13 Mailpit v1.35.0 (`def78fd`), #14 SeaweedFS 4.57 (`f1bfb54`), #20 the six
    NuGet updates (`dae897d`), #17 uuid 4.7.0 (`12afcd9`), #15 drift and drift_dev 2.36.0 with sqlparser 0.46.0
    (`d863103`), #16 go_router 18.2.0 (`f6699c2`), #19 sentry_flutter 10.8.0 with sentry 10.8.0 (`51cc1c8`). Each
    lock file moved only its PR's packages. PLAN §4 and this file's dependency list follow; ADR-0002, ADR-0003 and
    ADR-0026 got dated notes, their texts unchanged.
  - **#16** was closed by Dependabot itself: after PR #12's merge its job saw go_router 18.2.1 (2026-12-14) inside
    its 3-day cooldown, fell back to 18.1.5 as "latest", and closed the PR as up to date. Nothing was wrong with
    18.2.0, so it's applied.
  - **#18 sqlite3 3.9.3 is not applied.** Its hook downloads other prebuilt libraries: `releaseTag` `sqlite3-3.9.3`,
    and every `libsqlite3mc.*` hash in `lib/src/hook/asset_hashes.dart` changed (arm64 Android: `3ab76d9f…` →
    `a50c9218…`, 2,151,792 → 2,196,200 bytes). Both arm64 files were downloaded and their hashes checked. Same
    SQLite (source ID `2026-10-16 14:45:20 555e07ef…`), same SQLite3 Multiple Ciphers 2.7.1, the same 56 compile
    options and the same six ciphers. What changes: the build ("remove unused functions" and control flow guards,
    per its changelog), which drops the exports `sqlite3_key`, `sqlite3_rekey`, `sqlite3mc_cipher_count`,
    `sqlite3mc_cipher_index`, `sqlite3mc_cipher_name_copy`, `sqlite3mc_register_cipher`, `sqlite3mc_vfs_destroy` and
    `sqlite3mc_vfs_shutdown` (the app keys with `PRAGMA key`, not those). Waits for the owner, and a phone check
    that a database made by 3.9.2 opens with 3.9.3.
  - **#19's Android libraries** (devRelease runtime classpath, 81 before and after, none added or removed; all MIT):
    `io.sentry:sentry`, `sentry-android`, `-core`, `-ndk`, `-replay` and `sentry-bom` 8.66.0 → 8.68.0,
    `sentry-native-ndk` 0.17.6 → 0.17.7.
  - Checks: mobile format, analyze clean, generated code unchanged (build_runner, gen-l10n, swagger_parser), **963
    passed, 12 skipped**, coverage gate 99.7%; goldens 440 in Docker, none changed; dev debug APK builds; the release
    APK passes `check_apk_abis.sh` (three ABIs, six libraries each), the 16 KB check (12 libraries) and
    `check_manifest_reach.sh` (minSdk 24); `--tags api` against compose 8 passed. Backend: build 0 warnings, format,
    unit 671, architecture 10, licences and vulnerabilities clean; the image; Trivy 0.77.0 with CI's flags, 0 in all
    four targets; integration **343 passed, 0 failed, 0 skipped**; compose up healthy, config `0.1.0`; the migration
    bundle again (nothing applied, 155 currencies); down. Scripts: `check_scripts_test.sh` 52, `ci_tools_test.sh` 11,
    `ci_changes_test.sh` 22, `check_invisible_chars_test.sh` 20.
  - **A commit went in before its test run was read**: `12afcd9` (uuid). The run had named a path that doesn't exist;
    the right paths, run after, passed (434, 4 skipped), so the commit stands.
- **2026-12-16** (2C push 7: the owner's stop C2 review, seven fixes, and the 2C close-out)
  - MCR digests at the start: aspnet `d423e62c…` and SDK `8e275ae1…`, both as pinned. `main` at `7a697cf` (PR #21,
    merged by the owner): CI #58 and security #77 green. `main` merged into this branch (`8d1952e`, no conflicts).
  - The fixes, the checks and the goldens are in row 7 of "2C progress"; exit code 139 is under "2C close-out".
  - **A commit went in with a failing test**: `ae38431` (F11). Its countdown test didn't wait for the fake server's
    answer; the button was right. Fixed in `f1f24b3`, a new commit, before anything was pushed.
  - **Existing tests changed**, each because its rule changed: `urdu_style_test.dart` (AM/PM in full, two places),
    `app_startup_test.dart` and `database_error_screen_test.dart` ("from Google Play"; the latter also checks that the
    question names the key when there is one). `component_app.dart` and `components_golden_test.dart` use the app's own
    localization delegates. `ApiFactory.cs` gives hosts without a database the fake job client.
  - CLAUDE.md, Commands only: the scripts' commands with `-NoProfile -ExecutionPolicy Bypass`, `tool/dev_phone.ps1`, and the
    `api` tag. PLAN §10.2 and §21.2: `azp` was checked on the phone.
  - No new dependency. `contracts/` unchanged. The Dependabot PRs (#13–#20) untouched.

- **2026-12-16** (2C stop C2 done)
  - Every check ran; one failure (F11) and a short list for push 7, under "2C stop C2 results". Docs commits only.
  - Before the push: the aspnet digest changed, `ec3eec86…` → `d423e62c…`, with the fixed `libc6`; the SDK's
    `8e275ae1…` didn't. Nothing pinned.

- **2026-12-15** (2C stop C2 started)
  - MCR digests at the start: aspnet `ec3eec86…` and SDK `8e275ae1…`, both unchanged. Nothing pinned.
  - Owner's answers on push 6d recorded under the resume point ("For push 7" and the open item).

- **2026-12-15** (2C push 6d: the owner's stop C review, ten fixes in new commits on top of `7b9004e`)
  - MCR digests at the start: aspnet `ec3eec86…` and SDK `8e275ae1…`, both unchanged since stop C. Nothing pinned.
  - **Owner's answers**: Q1 yes (no "New sign-in" email for an account's first sign-in ever); Urdu "حذف" for delete
    and "تصدیق" for confirm; the Urdu screens are read once, at stop C2; F10 accepted (push 4's deviation); N1 is
    PLAN §10.4's Phase 4 review; the refused new password is dropped.
  - Commits: `921ad70` (F1), `2026650` (F4, F5), `f6ae131` (F3), `cf7bc40` (F6), `98443e5` (F2), `4379c23` (F7),
    `73448f2` (F8), `a9d8196` (F9), `5a4ca24` (generated code), `cafee9e` (Q1), `176e83b` (goldens), then the docs.
  - **Found on the way**: light mode had F2's fault too. The verify link's retry (`verify_requires_sign_in`) didn't
    work after Create account, only after Sign in; it does now. The generated files of F1 and F4 had been left
    behind (`5a4ca24`).
  - **Existing tests changed**, each because its rule or place changed: `email_link_screens_test.dart` (the
    expired link's new text), `app_test.dart` and `crash_reporting_test.dart` (Language and crash reports are in
    Settings), `database_error_screen_test.dart` (the new reason text), `integration_test/memory_scenario_test.dart`
    (the Language steps); on the server `LoginHandlerTests` and `GoogleSignInTests` (the new rule), and the email
    counts in `IdentityFlowTests`, `AccountFlowTests` and `EmailChangeFlowTests` (one fewer each). The reset test in
    `IdentityFlowTests` had counted one email too many before this push and waited out its 30 s; it's exact now.
  - **A test that depends on the PC**: `IdentityPipelineTests.A_rate_limit_answers_429…` needs nothing listening on
    `localhost:5432`. With compose's PostgreSQL up, its first request spends about 68 s on database retries, the
    one-minute limit resets, and the test fails. With compose down it passes, but the whole run takes 58 s, close
    to the minute. Run the integration tests with compose down. Not changed in this push.
  - No new dependency. `contracts/` unchanged.

- **2026-12-14** (2C push 6c: the owner's push 6b review, "fine", with two changes)
  - MCR digests at the start: aspnet unchanged (`ec3eec86…`); SDK still `90e7fd8e…`. **Owner's answer**: leave
    the SDK digest unpinned on this branch; when the aspnet digest changes, both go into a `build(deps)` change on
    `build/aspnet-rebuild` from `main` (recorded in the resume point, which before said "its own `build(deps)`
    commit" without naming the branch).
  - **Owner's answer**: ADR-0002's note on the normal open (a wrong recorded key with a hot journal reads as
    `fileDamaged`) is accepted as it is; the ADR says so.
  - **"Sign in to restore" is renamed "Set aside and sign in"** ("الگ رکھیں اور سائن اِن کریں"), the button's text
    only; the owner's choice from push 6b's suggestion. The confirmation dialog's button already had these words.
  - **The restore screen's icon** is `LucideIcons.archive` (flutter_lucide 1.84.0), instead of `cloud_download`.
  - **The longer label at 2x text**: the committed goldens show the error screen from the top, where the button
    is below the fold at 2x (except `data_error_unexpected` in RTL, where only its edge shows). A temporary golden
    test scrolled to the button in Docker: the Urdu label wraps onto two lines and nothing is clipped; English
    fits on one line. The test and its images were deleted, not committed.
  - PLAN §19's "Sign in to restore from your account" (2C and Phase 3) is the plan's own wording and wasn't
    changed.
  - No new dependency.
  - Commits: `fb16900` (the rename and the icon), `59a6e50` (goldens), then the docs.

- **2026-12-14** (2C push 6b: the owner's push 6 review, two fixes in new commits on top of `cf72476`)
  - MCR digests at the start: aspnet unchanged (`ec3eec86…`), so no `build(deps)` commit. **The SDK image's
    digest changed** (`aff8e563…` → `90e7fd8e…`); it isn't pinned on its own (the rule pins it when the aspnet
    digest changes), and the owner is asked in the report.
  - **What the source showed** (SQLite3 Multiple Ciphers 2.7.1 with SQLite 3.54.1, downloaded for reading only):
    the cipher is a VFS and decrypts journal records with the connection's key during a hot-journal rollback; a
    failed MAC is `SQLITE_NOTADB` on page 1 and `SQLITE_CORRUPT` on any other page; playback truncates the
    file to the journal header's size before reading any record, stops at the first record that fails, writes
    no page and keeps the journal. So push 6's rebuild could record a wrong key (it counted `SQLITE_CORRUPT`
    as a match), and the wrong key's open cut the uncommitted pages off the real file (no committed data lost).
    Measured on the real library: the journal's first record was page 2; the wrong key gave `SQLITE_CORRUPT`
    and cut the file from 311,296 to 12,288 bytes (its committed size), with the journal unchanged; the right
    key still rolled back.
  - **The fix**: keys are tried on copies only (ADR-0002). Two problems found while building it: a kill at the
    new copy step was swallowed by the quiet lookups' `on Object` catches (they now catch only
    `SqliteException`, `FileSystemException` and `DatabaseUnavailable`), and a failed copy during the rebuild
    was reported as `unexpected` (`databaseFailureOf` now reports its cause, `diskFull:fs:28`).
  - **The normal open is unchanged**: it opens the real files with the recorded key. With a wrong recorded key
    (`keyMismatch`) and a hot journal, the screen says `fileDamaged` instead, and the uncommitted pages are cut
    off as the right key's rollback would; nothing committed is lost and both reasons offer the same actions.
    Recorded in ADR-0002's consequences and raised in the report.
  - **The texts** (before → after, en and ur, in the report): `restoreFromAccountSignedIn`,
    `restoreFromAccountBody`, `signInToRestoreBody`, and `restoreFromAccountTitle`, found by checking the
    flow's other texts for the same promise. The rest of the flow (the set-aside list, its confirmations, start
    fresh, the error screen) promises nothing from the account. A name for the "Sign in to restore" button is
    suggested in the report, not applied.
  - No new dependency.
  - Commits: `4f4b893` (the key check), `c4314cf` (the texts), `e6e9690` (goldens), then the docs.

- **2026-12-14** (2C push 6: the database error screen's recovery)
  - MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`), so no `build(deps)` commit. No backend
    change, so no backend Docker checks; the auth layer is unchanged, so no `--tags api` run.
  - **A test changed on purpose**: `encrypted_database_test.dart`'s "a damaged key record is kept aside, and the
    database is set aside with no key" now gives its legacy entry another database's key, so no stored entry
    opens `kitaab.db` (renamed "a damaged key record no stored key can replace…"). With the rebuild, a damaged
    record next to an entry that opens the file is repaired at open, and a start fresh then sets the file aside
    with that key; both have their own tests in `set_aside_data_test.dart`.
  - **Start fresh with a damaged record had a kill gap** (found while writing the rebuild): it moved the record
    aside before writing `pending`, so a kill between the two left no record, and the next start would adopt
    `db.key.v1` and could set `kitaab.db` aside as `keyAbsent` under the wrong key. It now copies the record,
    and the new record replaces it atomically (ADR-0002 amendment).
  - **Found and fixed while testing the restart**: the work after the first frame (crash reporting, the
    session load, the remote config, which writes its cache to the database) kept running when a restore from
    Settings replaced the app, then used the disposed container (`UnmountedRefException`) and the closed
    database. It now checks after each step that its app is still the running one, and doesn't report an
    error the shutdown caused. The startup test "a restore from the running app…" restarts while that work
    runs.
  - `StartupServices` gains `overrides` (`@visibleForTesting`, added last to the app's providers), so the
    startup tests can launch the real app with a test configuration and a fake API client; production passes
    none.
  - The texts: `restoreFromAccountSignedIn` is the plan's wording ("Your account is signed in. Books come back
    when sync arrives in an update."), for the owner to confirm. 33 new texts in all, Urdu listed under
    "Machine-drafted Urdu".
  - No new dependency.
  - **Golden images**: the first run of the set-aside list at 2x text tapped the error screen's button below
    the fold (a missed tap, so the images would have shown the error screen); the test now scrolls to it
    first, and those 8 images were made again before the commit. The existing error-screen images changed
    only where the new "Sign in to restore" button is on screen.
  - Commits: `6d506dc` (feature), `acf14dd` (goldens), then the docs.

- **2026-12-14** (the owner's push 5 review: "fine", with three fixes, in their own commits before push 6)
  - **Sign-out after a restart didn't reach Google**: `PluginGoogleIdTokens.signOut()` returned early when this
    run hadn't set the plugin up, so a Google sign-in from before the app started was never forgotten. It now
    runs the same once-only `initialize` first, then the plugin's `signOut()`; best effort, never throws. The
    test "sign-out tells the plugin only once it was set up" was changed on purpose (the owner's request), and
    new tests check that a later pick doesn't set the plugin up again and that a failing set-up during sign-out
    doesn't throw. Because this now runs on every sign-out, `AuthService.signOut()` waits at most 5 s for the
    Google step (`googleSignOutTimeout`, like `logoutTimeout`), after this device is already signed out; a test
    with a plugin that never answers checks both.
  - **The stop C item "whether sign-out clears Google's chosen account" is replaced** by that unit test: read
    in the pub cache, `google_sign_in_android` 7.2.20's `authenticate()` always passes `useButtonFlow: true`
    (`lib/google_sign_in_android.dart` lines 84–94), and the Kotlin side then builds
    `GetSignInWithGoogleOption` (`GoogleSignInPlugin.kt` lines 174–175), so Google's sheet appears on every
    sign-in and the phone can't show the difference. The plugin's `signOut()` is `clearCredentialState()`.
  - **ADR-0030's "no `.so`" was unchecked**: the first check used `unzip -l`, which Git Bash here lacks, with
    its errors hidden, so every count was 0 without reading anything. Re-checked with `jar tf` from Android
    Studio's JBR: each of the ten AARs holds `classes.jar` (5–130 entries in all) and no `.so` or `jni/`; the
    stop B debug APK's native libraries are `libflutter`, `libdartjni`, `libsentry`, `libsentry-android`,
    `libsqlite3mc` and Flutter's debug-only Vulkan validation layer. ADR-0030 and the dependencies note say so.

- **2026-12-14** (2C stop B and push 5)
  - The owner reviewed push 4 ("fine") with one wording fix (`changeEmailSent`, done in push 5) and sent the
    Google dev clients. MCR digests unchanged at the start (`ec3eec86…`, `aff8e563…`), so no `build(deps)`
    commit. Push 4's CI read with `gh`: every job green except "Scan the image" (the known `libc6`
    CVE-2026-136270), so "CI result" red; security green.
  - **The client IDs** came pasted with an `http://` prefix and a trailing `/`; both were stripped, and both IDs
    end in `.apps.googleusercontent.com`. The web one is in `infra/.env` (`GOOGLE_WEB_CLIENT_ID`, git-ignored,
    checked with `git check-ignore`) and `mobile/config/dev.json`; the Android one in `infra/.env`
    (`GOOGLE_ANDROID_CLIENT_ID`). The owner checked the Android client (package `com.example.kitaab.dev`, the
    debug key's full SHA-1 from "After the Windows reinstall"); the consent screen is in Testing and the
    phone's account is a test user. With them, the API no longer logs "Google sign-in is off".
  - **The phone** (`88594fbf`): `assembleDevDebug` (330 s), then the install, which MIUI refused
    (`INSTALL_FAILED_USER_RESTRICTED`) until its "Install via USB" prompt was accepted on the phone. The owner
    tapped Continue with Google on Create account and Agree on Google's consent prompt; Settings › Account then
    showed the confirmed address, "Add a password / Not set" and Google linked.
  - **`azp` verified**: the API log shows **two Google sign-ins** (10:20:47 and 10:23:33 UTC, both 200) and
    **one sign-out** (10:21:38, 204), and no "Google ID token rejected" line. The other `/v1/auth/google` line
    (10:20:46) is the signing-key fetch inside the first request, not a third sign-in (owner's correction to
    the report). No address appeared in the log. So **B2 isn't needed**. Whether sign-out clears Google's chosen
    account is left for stop C (owner's correction: it wasn't clear that Google's account list appeared on the
    second sign-in).
  - **The licence of the Android libraries** (owner, 2026-12-14): `google_sign_in_android` brings in Google
    libraries under the Android Software Development Kit License. The owner approved them on conditions, all
    met: the full list from the dependency tree with each POM's licence (10 libraries, none under another
    licence, so no stop); only through the plugin, unmodified, from Google's Maven; none used by our own Dart
    or Kotlin. ADR-0030 records it, with an amendment to ADR-0014; the gap in CI's licence gate is an open item
    under the resume point.
  - `app_config_test.dart`'s dev config test expected no Google client ID; it now expects the dev web client's
    form (the committed value changed at stop B), and staging and prod still none.
  - **Golden images that changed** (made in local Docker): the outlined `ProgressButton` sample; Change email's
    answer (the new wording); the Account screen's Google row, which now opens the Google screen and so shows a
    chevron, wherever that row is on screen (not at RTL 2x, and only at LTR 1x for the unverified account).

- **2026-12-14** (2C push 4)
  - The owner reviewed push 3 ("fine") and asked for push 4 as planned, with B1 first in its own commit. MCR
    digests unchanged at the start (`ec3eec86…`, `aff8e563…`), so no `build(deps)` commit. Docker Desktop was
    started by hand after a reboot.
  - **Correction to push 3's log and report**: they said only `errorVerifyRequiresSignIn` wrote گوگل. Four
    other push 2 texts did too (`errorAuthSocialTokenInvalid`, `errorAuthLinkRequiresSignIn`,
    `errorAuthProviderConflict`, `errorAuthProviderUnavailable`). All five now write "Google", and a test checks
    every Urdu text and email.
  - `EmailChange.cs` read before wording the app's text after `POST /v1/me/email`: always 202 with a pending
    row; a free address gets the confirm link, a taken one none (its active holder gets an "address taken"
    email), one reserved for another account's revert nothing; the current address always gets
    `email_change_requested`; `email_unchanged` is checked before the re-auth token is spent. So the app's text
    promises only "an email from us" at the new address, and the same text shows for every address (a test
    checks a free and a taken one).
  - The deleted-account screen is opened by the router's listener when the session ends as `accountDeleted`
    (from any state but signed out), so a refresh, any call or this device's own deletion lead there without
    each screen navigating; the sign-in screen opens it itself, because a refused sign-in never had a session.
  - The re-auth sheet is shown on the root navigator: on the shell's navigator the bottom bar showed under it
    (seen in the first golden).
  - **Deviation**: the plan's "Offline: the button is disabled with a reason" became "the re-auth answers
    offline and nothing is sent", because the app has no connectivity package and the plan adds none.

- **2026-12-13** (2C push 3)
  - The owner reviewed push 2 ("fine") with two fixes (the api test's limit comment, `errorAuthLinkRequiresVerification`),
    and before the push found that the router refused a path-only link location; all three are in push 3 (row 3
    of "2C progress"). MCR digests unchanged. Docker Desktop was already running.
  - Root cause of the forced-update test hang, found while running the suite: `AuthSession`'s change stream
    is synchronous, so the first session load inside `tester.runAsync` ran the new `AccountProfile` listener in
    the fake-async zone; its database deletes waited for fake-zone microtasks that `runAsync` doesn't run, and
    the config refresh's write queued behind them. A sign-out now clears the cache only when one is stored.
  - Flutter 3.50.1's Android embedding sends a deep link as `intent.getData().toString()` (the whole URL, at a
    cold start through the initial route and later through `pushRouteInformation`), after its own check that
    the intent is self-sent or matches a declared filter (`IntentUtils`); embeddings before flutter/engine#41836
    sent the path, query and fragment only. The router now takes both.
  - Push 2's Urdu `errorVerifyRequiresSignIn` writes "Google" in Urdu script (گوگل), unlike the emails and the
    other texts; left as reviewed, raised in the report.

- **2026-12-13** (2C push 2)
  - PROGRESS's Android SDK row corrected (owner): android-35 and android-36 installed; android-37.0, seen
    before the setup, was removed during it.
  - Push 2, the auth core (row 2 of "2C progress"). MCR digests unchanged. Docker Desktop had to be started
    by hand again. Every local check passed, including the Docker checks in order and the `api` tests against
    compose.

- **2026-12-13** (2C stop A)
  - Push 1 on PR #12: CI #38 and security #56 green (docs only; Backend and Mobile skipped).
  - The owner's setup is done. Claude checked it (`flutter doctor -v` green for Android; the phone `88594fbf`
    as `device`), built the dev debug APK once (997 s; Gradle again fetched Platform 35 and CMake 3.22.1),
    which created the new debug keystore, and recorded its SHA-1 and SHA-256 (not the keystore).

- **2026-12-12** (2C start)
  - `main` at `2d5accb` (PR #11, 2B2, merged by the owner with a merge commit; CI #37 failed only in the image
    scan, security #55 green; see "2B2 close-out"). The MCR digests were unchanged.
  - The owner reinstalled Windows; the read-only toolchain check is under "After the Windows reinstall".
  - The 2C plan was approved with seven answers and four additions (see "2C plan"). Branch `phase-2-app-auth`
    created from `2d5accb`; push 1 (docs) made.

- **2026-12-07** (2B start)
  - `main` at `f1936d2` (PR #9 merged; CI #14 and security #32 green). The merged branch
    `phase-2a-close-out` was deleted with `git branch -d`.
  - The 2B plan was approved with the owner's five answers (section "2B plan"); 2B is split into 2B1
    and 2B2. Branch `phase-2-backend-account` was created from `main`, and this plan is its first commit.
- **2026-12-07** (2A close-out)
  - `main` pulled at `0bc635a` (PR #8, 2A, merged); branch `phase-2a-close-out` created from it.
  - Email previews use each email's real link page; new_sign_in shows "Android"/"iOS"; the owner's Urdu
    wording in `ur.json`. One commit each (test, fix, fix), then a docs commit. PBKDF2 timing awaited
    the owner.
  - PR #9 green. The CI's PBKDF2 timing recorded under the resume point (median 109 ms on CI's CPU);
    the six account emails in `ur.json` marked as reviewed by the owner.
- **2026-12-06** (Phase 2 start)
  - Phase 1 closed: PR #7 squashed into `main` as `db4d58f`; its docs-only CI run skipped Backend and
    Mobile with "CI result" green.
  - The Phase 2 plan approved (six PRs, above), with the owner's answers. PLAN §19 updated: the items
    that need later phases moved, each with its reason, and added to Phases 3, 4, 5 and 6; Phase 2
    item 14 (the database error screen's recovery) added; `identity.login_throttle` in §7 with its
    retention; §20 has the Phase 2 owner timeline.
  - Branch `phase-2-backend-identity` created from `main`.
- **2026-12-06**
  - PR #6 (`phase-1-review-fixes`) merged into `main` as `eb54c6e`, with the bot's 40 new golden
    images (`7a1f26a`); CI #3 and security #21 passed on it. "CI result" made a required check in
    "protect-main", next to the 4 security checks. The branch deleted on GitHub; it was already gone
    locally.
  - Phase 1 close-out on `phase-1-closeout`: the resume point and the unverified items updated (docs
    only).
- **2026-12-05**
  - After the Phase 1 merge: `main` pulled (`450ed31`); the two merged branches deleted and the
    GitHub Desktop stash (build outputs only) dropped; `phase-1-review-fixes` created.
  - Phase 1 review fixes, items 1–5 (see "Phase 1 review fixes" under the resume point), one or more
    commits each, test-first. Not pushed.
  - Second review follow-ups, items 1–5 (see "Second review" under the resume point), one commit
    each, every new test red before its fix. Not pushed.
- **2026-12-02**
  - Phase 0 step 1: read CLAUDE.md and SPEC.md; checked the package status and costs; sent the
    questions; the owner answered.
  - Phase 0 step 2: `git init`; committed the original files on `main`; wrote the Phase 0 documents on
    `phase-0-discovery`; committed them. Stopped for the owner's review.
  - Phase 0 review:
    - applied the owner's answers: ADRs 0019–0024 added; 0001, 0002, 0006, 0007, 0016 and 0018 amended
    - updated SPEC §16 and CLAUDE.md
    - updated PLAN §2, §4, §6.3, §7, §8, §11, §15, §17–§21
    - added `docs/design/visual-directions.html`, checked with headless Chrome screenshots of all
      three directions in light and dark, English and Urdu
    - committed; stopped again for the owner's decision on the direction
  - **Phase 0 approved.**
    - Direction A, Sukoon (ADR-0025); PLAN §12 marked as decided.
    - PIN reset made a one-time, default-on choice when app lock is turned on. ADR-0024 rewritten,
      including what happens when reset is off. Updated SPEC F4, PLAN §8, §15.4, §19 and R18.
    - SPEC §14 audit-retention line.
    - PLAN and the sync protocol marked accepted; PLAN §21.1 closed.
    - Committed, then merged `phase-0-discovery` into `main` by fast-forward.
  - PIN-reset follow-ups (owner), committed on `main`; ADR-0024, SPEC F4, PLAN §15.4, §19 and R18
    updated:
    - Back doesn't answer the question.
    - A different account signing in never sees the old data.
    - Erase syncs first, or counts the unsynced changes that will be lost.
    - The shared-Google-account limit is stated.
  - Added `origin` (https://github.com/junaidahmedkhandev/budget-tracker.git). The push failed because
    there are no GitHub credentials in Claude's session (the sign-in dialog couldn't open); the owner
    pushed `main` with GitHub Desktop.
  - Setup change (owner):
    - The Windows upgrade and the move to `C:\dev\budget-tracker` are dropped. The repo stays at
      `E:\C Work\GitHub\Budget-Tracker`.
    - Updated PLAN R16, §20, §21.2 and ADR-0016.
    - Docker Desktop and path-with-space problems get reported when they appear, and the owner decides
      then.
  - Phase 1 Part B start (after PR #1 was merged into `main` with CI green):
    - `phase-1-foundations` was already level with `main`.
    - The Flutter SDK at `E:\FLutterSDK\flutter` was moved from 3.32.4 to 3.50.1 in place (owner's
      choice, instead of a new install in `C:\dev\flutter`). Flutter and Dart analytics turned off;
      `core.longpaths` set. Docs updated to the new SDK location. Stopped so the owner can restart
      VS Code.
  - **New requirement: device reach** (owner): checked that Flutter 3.50.1 (`DEFAULT_PLATFORMS`,
    `minSdkVersion` 24), `sqlite3` 3.9.2 (prebuilt sqlite3mc for Android arm, arm64, x64) and
    `sentry_flutter` 10.7.0 (Sentry NDK 0.17.6 AAR: armeabi-v7a, arm64-v8a, x86, x86_64) support all three
    ABIs. Wrote ADR-0026; updated SPEC, PLAN, ADR-0014 and ADR-0017.
  - Step 9: created the Flutter project in `mobile/` with the device-reach settings and check scripts.
  - Step 10: Dart money, time, ID and text primitives; every Dart vector suite passes.
  - Step 14: CI. 14.1 the 16 KB alignment check and the coverage gate; 14.2 `mobile.yml`, Update goldens,
    and the security jobs for sources and Dart dependencies. Stopped at push point 2 for the owner.
  - Push point 2 (2026-12-04): the owner pushed and opened PR #3; the bot committed the golden images.
    Claude reviewed a sample of them, then fixed the first CI results in separate commits: the
    launcher name as a manifest placeholder (AGP 9 turned resValues off), AGP 9.3.3 after reading the
    AGP 9.0–9.3 notes, the Gradle cache, and an oasdiff ignore entry for the deliberate
    `/v1/config` change. Docs now say PR #3, and that the bot's push starts workflows that wait for
    approval. Stopped for the owner to push.
  - Second CI round on PR #3 (2026-12-04): 8 of 9 green; Android builds. Fixed in separate commits:
    - `check_manifest_reach.sh` read aapt2's format from its source (`minSdkVersion:`; `sdkVersion:`
      still accepted), took over the launcher-name check (`--label`, one CI step instead of two),
      counts `uses-feature-sdk-23` as required, and prints the whole badging output on failure.
      Found on the way: a declared required feature made the script exit silently (grep with no
      match under `pipefail`); the old test checked only the exit code. Fixtures now follow the real
      layout; 52 script tests.
    - No DEBUG banner in `KitaabApp` and `DatabaseErrorApp`.
    - AmountText's kind icon fills the amount's line at the user's text size (minimum 20 px).
    - TransactionRow: above 1× text, an amount that doesn't fit beside the text gets its own
      end-aligned line at full size; 1× unchanged.
    - Each golden fix has widget tests that fail on the old code (432 Flutter tests pass; the golden
      dry run passes all 128). Images not regenerated (the owner re-adds the label after pushing).
      Stopped for the owner to push.
  - Amount layout round (owner, 2026-12-05; before the push, so goldens are regenerated once):
    - Real-font loading shared (`test/helpers/real_fonts.dart`, used by the golden config and the new
      `amount_layout_test.dart`); `pumpComponent` moved to `test/helpers/component_app.dart`.
    - Measured with the real fonts on a 360 dp phone at 1×, the old 2:1 split gave the amount 88 px:
      "−Rs 12,500.00" (118.2 px of text) shrank to 0.65 with the pushed 12.8 px icon and 0.60 with
      the 24 px icon; "−Rs 1,25,000.00" (133.3 px) to 0.59 and 0.55; "−Rs 1,250.00" (107.6 px) to
      0.71 and 0.65.
    - AmountText's icon: the font size at the user's text size (16 px at 1×), minimum 16 px.
    - TransactionRow: the amount takes its natural width and the text the rest, at every text size;
      own end-aligned line when the text would get less than half the free space (264 px on a
      360 dp phone, so the amount may use 132 px: Rs 1,250.00 needs 127.6 px with the icon and stays
      beside; Rs 12,500.00 needs 138.2 px and Rs 1,25,000.00 153.3 px, so they get their own line);
      shrinks only when wider than the whole row.
    - StatTile already shrank only when wider than the tile; tests at 2× pin it. `naturalWidth`
      added; the gallery's StatTile sample stacks when a tile wouldn't fit its half.
    - BudgetBar and the keypad show no AmountText; the gallery's AmountText column already gives
      each amount the full width.
    - A raw U+00A0 reached `amount_layout_test.dart` through Claude's tool input even inside a quoted
      heredoc; caught by the invisible-character check before the next commit and fixed there.
      Write `\u` escapes with `perl … chr(92)` and run the check before each commit.
  - 40% rule (owner, 2026-12-05): with "half", every amount of Rs 10,000 or more with paisa took two
    lines on a 360 dp phone. The text now keeps at least 40% of the free space, so the amount may
    use 158.4 of 264 px. Tests: Rs 1,25,000.00 beside the title at 1×, Rs 12,50,000.00 on its own
    line.
  - Decimals default (owner, 2026-12-05): SPEC F33 and PLAN §6.2 say decimals are off for PKR by
    default; the components defaulted to `MoneyFormatOptions()` (paisa on), and nothing reads a
    setting yet (the Settings screen is Phase 6, `decimals_by_currency` syncs from Phase 2). Now the
    components and the keypad take the default from the currency (see "The decimals default" under
    Carried forward); `formatMoney` and the `money.format` vectors are unchanged. The gallery shows
    the default plus one sample with paisa on.
  - Re-measured under the 40% rule (real fonts, 360 dp phone, 1×, expense with its 16 px icon; the
    amount may use 158.4 px). Everything was full size.
    - Paisa off: every amount measured stays beside the title, from Rs 1,250 (101.8 px) up to
      Rs 1 crore: Rs 10,000,000 (148.8 px) and Rs 1,00,00,000 (153.3 px).
    - Paisa on: up to Rs 999,999.00 (148.8 px) and Rs 9,99,999.00 (153.3 px) stay beside; from ten
      lakh they get their own line (Rs 1,250,000.00 163.9 px, Rs 12,50,000.00 163.9 px).
    - StatTile (half a 360 dp row is 160 px): income Rs 185,000 needs 155.0 px at 1× and 271.3 px at
      2×; spending Rs 64,250 144.4 px and 250.4 px.
  - **Push point 2 done** (2026-12-05): all 9 checks green on PR #3 at `9e54cbe` (the bot's goldens);
    the owner pulled it. PR #3 stays open until Phase 1 is done.
  - Stop point 2 (2026-12-05): the owner installed Android Studio and decided on no emulators for now
    (ADR-0026 amendment; the API 24 and 1–2 GB checks are unverified items due before release).
    Claude checked the setup first and reported; with the owner's approval installed cmdline-tools,
    platform 36 and NDK 28.2, and accepted the licenses. The `.fake` line in `.gitignore` appeared
    again, uncommitted, and was left out of the commits (not Claude's).
  - Stop point 2 on the phone (2026-12-05): the owner connected the Redmi Note 11 (recorded as
    the development phone). Steps 15–17 done: local release build and CI's APK checks, arm64 and 32-bit runs, the
    owner's manual checks, the encrypted-DB spike (ADR-0002 final) and the Urdu font benchmark
    (ADR-0015: Nastaliq everywhere). Found and fixed on the way, each in its own commit: Kotlin
    incremental compilation across drives; the memory scenario swallowed its own failures in profile
    mode (the app's error handler replaced the test framework's) and stopped at the gallery's back
    button in Urdu; `memory_check.ps1` misread the exit code and the report file. Step 18: the memory
    budget is exceeded, so Claude stopped for the owner's decision (ADR-0026).
  - Owner's answers after push point 3 (2026-12-05; CI green on `fba4a91`, the bot's goldens, pulled):
    - Memory evidence on the development phone: the release build after ART compile and the profile
      scenario, at 1080p and at 720 × 1600 (`wm size`/`wm density`, reset after every run). MIUI
      refused `wm size` until the owner turned on "USB debugging (Security settings)" and adb was
      restarted; the first two "720p" runs were really 1080p, caught and relabelled, and the script
      now stops if the size didn't apply. Results and proposed budgets in ADR-0027 (Proposed).
    - The Redmi Note 11 is recorded as the development phone, its numbers optimistic; SPEC §15 and
      ADR-0016 unchanged; a 2–4 GB phone added to the before-release list. Wording that called it the
      reference phone (PROGRESS, ADR-0015, ADR-0026, CLAUDE.md, the benchmark's comment) corrected.
    - Platform 35 and CMake 3.22.1 kept (owner). `stay_on_while_plugged_in` was never changed: MIUI
      refused the write, and it reads 0.
    - **The `.fake` line in `.gitignore` comes from the Ionide F# extension** (`ionide.ionide-fsharp`
      8.1.0 in the owner's VS Code, active because the repo has .NET projects). When `.fake` (the
      cache folder of FAKE, an F# build tool) isn't in the workspace `.gitignore`, it asks "You are
      missing entries in your .gitignore for Ionide-specific data files. Would you like to add
      them?"; **Add entries** appends a blank line and `.fake` with no final newline (its
      `appendFileSync`), which matches the line exactly. Nothing in the repo writes it, and there's
      no workspace `.vscode` folder. Its setting is `FSharp.suggestGitignore` (default true); "Don't
      show again" in the prompt, or that setting set to false, stops it. Not committed; the owner
      decides.
  - ADR-0027 review (owner, 2026-12-05): accepted with changes, then applied, each part committed:
    - MiB everywhere (ADR, PLAN, script output); the old "MB" figures were already MiB in practice.
    - An estimated release-build scenario peak: the Home gap at 720 × 1600 between a just-installed
      profile build (149,226 KiB, measured for this) and the compiled release build (89,361 KiB) is
      59,865 KiB, so the 188.9 MiB peak becomes about 130.4 MiB for what users run.
    - The Dart heap measured automatically: `test_driver/memory_driver.dart` samples the isolate group
      through the VM service from the host (`flutter_driver` now a direct dev dependency). Peak used
      22.9 MiB against 40.
    - Carried forward: `--split-debug-info`/`--obfuscate` with Sentry symbols (Phase 2), the Impeller
      OpenGLES test with a frame-time benchmark (Phase 7).
    - PLAN §3.4, `memory_check.ps1` (release Home after compile at the phone's screen and 720 × 1600,
      the scenario at 720 × 1600, MiB, a breakdown, the screen reset in `finally`), the parser test
      (real Android 13 output, 5 pass) and `MemoryBudget.scenarioMaxRssBytes` (265 MiB) updated.
      Re-measured: within the budget and the alarms. Step 18 done; the Phase 1 acceptance review is
      at the top. Done with the phone, so the owner can turn MIUI's security toggle off.
    - `.gitignore` restored with `git checkout -- .gitignore` after the owner uninstalled Ionide.
  - Owner review before push point 2 (2026-12-04): Update goldens split into a read-only `generate`
    and a no-project-code `commit` job with an untrusted-artifact check; then, because "Run workflow"
    exists only for workflows on the default branch, it starts from the `update-goldens` PR label and
    pushes only onto the exact head commit it tested; `mobile` reruns by closing and reopening the PR.
  - Owner resumed after a usage limit (2026-12-04): restored the saved 13.2 WIP (`c0fd470`) without its
    accidental `sync-protocol.md` heading, finished 13.2 and 13.3, confirmed origin has no wip branch,
    and deleted the local `wip/stage-12-13-incomplete`.
  - Step 13.3: goldens for every component and the Phase 1 screens, Linux only, no images yet;
    full-screen messages scroll at 200% text.
  - Step 13.2: components, the dev-only gallery and their tests (resumed from the owner's saved WIP
    commit `c0fd470`, without its accidental `sync-protocol.md` change).
  - Step 13.1: fonts, Sukoon tokens, type scale, theme, contrast re-check.
  - Owner review after step 12: an unreadable key is not a lost key. `resetOnError` turned off (the
    11.2.0 default would delete the key on a read error); unreadable, damaged and wrong keys show the
    data error screen with Try again and change nothing; a confirmed Start fresh after two failed
    retries; only a truly absent key moves the file aside automatically. 387 tests.
  - Step 12: encrypted database, key handling, backup exclusions, host spike (ADR-0002).
  - Owner review after step 11 (all done before step 12):
    - **`temp_store` back to memory**, the build's default (`TEMP_STORE=2`). The owner's reasons: temp
      files might be unencrypted, and the code never sets `sqlite3.tempDirectory`, so on Android a large
      sort could fail to open a temp file. Checked in the SQLite3MultipleCiphers docs
      (https://utelle.github.io/SQLite3MultipleCiphers/docs/architecture/arch_temp_files/): since 2.6.0
      temp files **are** encrypted (ChaCha20, random keys) when the main database is encrypted; they're
      plaintext only for an unencrypted