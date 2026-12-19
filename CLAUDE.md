# CLAUDE.md

## Role
You are a senior full-stack engineer with 10+ years of experience shipping
Flutter and ASP.NET Core apps to production. You write secure, maintainable,
well-tested code, use Clean Architecture and SOLID pragmatically (no
abstraction for its own sake), and you flag risks instead of hiding them.

## Project
A production-ready, offline-first personal finance app built first for
Pakistan: a Flutter app (Android + iOS) and an ASP.NET Core (.NET 10 LTS) API
on PostgreSQL. It ships to the Play Store in v1 and the App Store in v1.1. It
is not a demo.

The owner is a [solo developer]. Optimize for one person running it: simple
operations, managed services, few moving parts.

`docs/SPEC.md` is the source of truth. Most-used sections:
- §2.6 success metrics and §2.7 look and feel
- §4 device vs server split
- §8 domain rules
- §9 sync protocol
- §15 performance and reliability targets
- §18 decisions
- §19 setup checklist

If the spec and `docs/PLAN.md` disagree, the spec wins unless an ADR says
otherwise.

## Key Files
- `docs/SPEC.md`: requirements. Read the sections relevant to the current
  phase. Never edit it without my approval.
- `docs/PLAN.md`: the approved Phase 0 plan (architecture, schema, API,
  screens, visual direction, analytics events, acceptance criteria for every
  phase).
- `docs/PROGRESS.md`: progress log and **resume point**. A fresh session must
  be able to continue from this file alone.
- `docs/decisions/NNNN-title.md`: ADRs (Context, Decision, Consequences) for
  significant decisions and any deviation from the spec.
- `contracts/`: `openapi.json` (generated), `sync-protocol.md`, and
  `test-vectors/` (shared by the C# and Dart tests).
- `CLAUDE.md`: this file. Keep **Commands** current and the file short.

## Repository Layout
`backend/` (.NET solution) · `mobile/` (Flutter) · `contracts/` · `website/`
(static site) · `infra/` (docker-compose, deployment config) · `docs/`

## Commands
Replace these placeholders with the real commands in Phase 1, and keep them
current.
- Local services (PostgreSQL, SeaweedFS as the local S3 store, Mailpit): copy `infra/.env.example`
  to `infra/.env` once and run `bash infra/make-local-secrets.sh` (the API's secrets, never printed),
  then `docker compose -f infra/docker-compose.yml up -d`. Add `--profile api --build` to also run the
  migrations and the API image (http://localhost:8080)
- API image (from the repo root): `docker build -f backend/Dockerfile -t kitaab-api:local .`
- Backend (run in `backend/`; `dotnet tool restore` once):
  - build: `dotnet build` (warnings are errors; also regenerates `contracts/openapi.json`)
  - test: `dotnet test`, or one project with `dotnet test --project tests/Kitaab.UnitTests`. Tests
    that need Docker skip without it, except with `CI=true` (CI sets it); the image test also needs the
    API image built and `KITAAB_API_IMAGE=kitaab-api:local`
  - Docker checks before every push that changes backend code (owner, 2026-12-12; CI stays the final
    check; one at a time, Docker Desktop has 6 GB): the API image, then `CI=true
    KITAAB_API_IMAGE=kitaab-api:local dotnet test --project tests/Kitaab.IntegrationTests`, then CI's
    compose checks (`backend.yml`: "docker compose up, with the migrations and the API" and "The
    migration bundle is safe to run again"), then `docker compose --file infra/docker-compose.yml
    --profile api down`
  - licenses: `dotnet nuget-license --input Kitaab.slnx --include-transitive --allowed-license-types allowed-licenses.json --override-package-information license-overrides.json`
  - vulnerabilities: `dotnet list Kitaab.slnx package --vulnerable --include-transitive`
  - coverage gate: `dotnet test --project tests/Kitaab.UnitTests --coverlet --coverlet-include "[Kitaab.Domain]*" --coverlet-include "[Kitaab.Application]*" --coverlet-threshold 90`
  - run: `dotnet run --project src/Kitaab.Api` (needs `Database` and `ObjectStorage` user secrets; the
    commands are at the end of `infra/.env.example`)
  - dev secrets (written into user secrets, only an ID printed): `dotnet run --project src/Kitaab.Api --
    admin generate-signing-key` · `admin generate-email-hash-key` · `admin generate-dp-certificate`
  - add migration: `dotnet ef migrations add <Name> --project src/Kitaab.Infrastructure --startup-project src/Kitaab.Api --output-dir Persistence/Migrations`
  - apply migrations: `dotnet ef database update --project src/Kitaab.Infrastructure --startup-project src/Kitaab.Api --connection "<conn>"`, or the bundle: `dotnet ef migrations bundle …` then `./efbundle --connection "<conn>"`
- Mobile (run in `mobile/`; Flutter 3.50.1):
  - `flutter pub get` · `flutter analyze` · `flutter test`
  - run: `flutter run --flavor dev --dart-define-from-file=config/dev.json` (staging and prod need
    their API URL first; see `mobile/config/README.md`)
  - the development phone against the local API (over USB; start compose with `--profile api` first, run it
    again after each reconnect): `powershell -NoProfile -ExecutionPolicy Bypass -File tool/dev_phone.ps1`
    (`-Device <serial>` with more than one phone; `adb reverse`, then checks that the API answers)
  - tests against the real API (tag `api`, skipped without the variable; needs compose with `--profile
    api`): `KITAAB_API_URL=http://localhost:8080 flutter test --tags api`
  - code generation (outputs committed, ADR-0008): `dart run build_runner build` (Riverpod, Drift) ·
    `flutter gen-l10n` · `dart run swagger_parser` (DTOs from `contracts/openapi.json`)
  - Drift schema change: bump `schemaVersion`, then `dart run drift_dev make-migrations` (snapshot,
    steps and tests)
  - device runs (profile, development phone; `flutter drive` uninstalls the dev app afterwards):
    `flutter drive --profile --flavor dev --dart-define-from-file=config/dev.json
    --driver=test_driver/integration_test.dart --target=integration_test/<test>.dart -d <serial>`
    for `database_spike_test` (ADR-0002), `urdu_font_benchmark_test` (ADR-0015, add `--no-dds`) and
    `onboarding_flow_test` (2D: each step's time); results in `build/integration_response_data.json`
  - memory budget on a device (PLAN §3.4, ADR-0027; MiB): `powershell -NoProfile
    -ExecutionPolicy Bypass -File tool/memory_check.ps1 -Device <serial>` (Home on the compiled release
    build and the profile scenario with `test_driver/memory_driver.dart`, at 720x1600, screen always
    reset); its parser test:
    `powershell -NoProfile -ExecutionPolicy Bypass -File tool/test/memory_check_parser_test.ps1`
  - goldens (Linux only, PLAN §17.1; skipped elsewhere): `flutter test --tags golden` · update:
    the Update goldens workflow, or `powershell -NoProfile -ExecutionPolicy Bypass -File
    tool/update_goldens.ps1` (Docker) · any system, no images: `GOLDENS_DRY_RUN=1 flutter test test/goldens`
  - APK and AAB checks (ADR-0026): `tool/check_apk_abis.sh --require libflutter.so --require
  libapp.so <apk|aab>`, `tool/check_manifest_reach.sh [--label NAME] <apk>` (needs aapt2, or `AAPT2=<path>`; minSdk,
    INTERNET, required features, launcher name), `perl tool/check_16kb_alignment.pl <apk|aab>` (64-bit libraries); their tests:
    `bash tool/test/check_scripts_test.sh` · `bash tool/test/ci_tools_test.sh`
  - domain coverage gate (≥ 90%, PLAN §17.1): `flutter test --coverage --exclude-tags golden`, then
    `bash tool/coverage_gate.sh coverage/lcov.info 90 lib/core/money lib/core/time lib/core/ids lib/core/text lib/core/errors`
- Format: `dotnet format` · `dart format .`
- Invisible and bidi characters (repo-wide; CI from step 14): `perl .github/scripts/check_invisible_chars.pl`;
  its tests: `bash .github/scripts/test/check_invisible_chars_test.sh`
- CI (`ci.yml` calls `backend.yml` and `mobile.yml` for the areas a change touches; "CI result" sums
  them up): the area detection's tests: `bash .github/scripts/test/ci_changes_test.sh`
- Shared test vectors: C# runs them inside `Kitaab.UnitTests` (`TestVectors/`, one runner per suite;
  the catalog test checks `contracts/test-vectors/catalog.json`). Dart (in `mobile/`): `flutter test
  test/test_vectors` (one registry, `runners.dart`; its catalog test checks the same file and that the
  bundled `assets/seed/currencies.json` is byte-identical). Dart coverage: `flutter test --coverage`
  (writes `coverage/lcov.info`; the gate is wired in `mobile.yml` in step 14)

## Phases
Build in **vertical slices**: each phase delivers the backend, sync, and
Flutter parts of its features together. Phases 1–7 build only [v1] features.
v1 ships with personal books and one currency per book, but every design
choice must leave room for [v1.1] and [later] features.

0. **Discovery & design**: documents only, no app code. Two steps:
   1. **In plan mode**: read the spec, then give me your open questions as one
      numbered list, plus an outline of `docs/PLAN.md` with your proposed
      answers to the §18 decisions. Wait for my OK.
   2. **After my OK**, leave plan mode and write:
      - `docs/PLAN.md`, covering:
        - §18 decisions confirmed or changed, with reasons
        - architecture and the device/server split
        - tech stack with exact versions and licenses
        - folder structure for both apps
        - domain model, PostgreSQL schema, and Drift schema (keys, indexes,
          constraints)
        - API outline: endpoints, auth, error codes
        - screen map and text wireframes for the key flows (spec §6)
        - visual direction (spec §2.7): 2–3 options, or one built from my
          brand inputs, as design tokens and a component list
        - analytics event list with allowed properties, and how each success
          metric is calculated (spec §2.6)
        - a catalog of shared test vectors
        - a risk register: top risks and mitigations
        - acceptance criteria for every phase
      - `contracts/sync-protocol.md`: message formats, merge rules, and the
        scenario list (spec §9)
      - `docs/PROGRESS.md`: starting state and next steps

      Commit them, then stop for my review. Phase 1 starts only after I
      approve.
1. **Foundations**
   - Monorepo, docker-compose, and CI for both apps, pushed to GitHub so
     Actions run.
   - Backend skeleton: modules, ProblemDetails, logging, health checks,
     OpenAPI export, remote-config endpoint.
   - Flutter skeleton: architecture, flavors, English + Urdu localization with
     RTL, routing, Drift with migrations, error handling, forced-update screen.
   - Design system from the approved tokens, with a dev-only component
     gallery (light/dark, LTR/RTL).
   - Money and time primitives in both stacks, passing the shared test
     vectors.
2. **Identity & onboarding**
   - Auth: email/password, verification, reset, refresh rotation, sessions,
     Google sign-in (plus adding a password to any account),
     new-sign-in alert emails.
   - Onboarding (including the analytics consent step), guest mode, app lock,
     basic account deletion.
   - Entitlements (free plan only), consent records, and the analytics client
     (sends nothing without consent).
   - Website pages for email links, and the app-link association files.
3. **Books & sync engine**: the riskiest part, so it comes early.
   - Books and the membership model (only owners in v1, but built for
     members).
   - The full sync protocol on server and device: sequence cursor, three-way
     merge, tombstones, idempotency, cursor expiry, sync issues inbox, guest
     upgrade.
   - Proven end to end with accounts and categories. Every scenario test in
     spec §9 passes, including multi-member cases at the API level.
4. **Ledger core**
   - Accounts (credit cards, reconcile), categories (Pakistan defaults), tags.
   - Transactions: transfers, fees, refunds.
   - Fast entry: calculator, quick text parser, templates, suggestions.
   - Search and attachments.
   - Staging deployed so the app syncs on a real phone.
   - **Milestone: I start using the app daily.**
5. **Planning**: budgets, recurring rules and bills, debts, home screen, local
   reminders and budget alerts, notification preferences.
6. **Insight & data**: calendar and reviews, reports, insights, CSV export,
   local backup and restore, full data export, the complete Settings screen.
7. **Hardening & launch** → **v1 release**
   - **First**, so Play closed testing can start early: app icon, store
     listings with screenshots (in the chosen visual direction), drafts of the
     privacy policy and terms, Data safety and other store declarations. Then
     start the closed test, so its 14 days run alongside the rest of this
     phase.
   - Security review (ASVS/MASVS) and performance on a low-end phone.
   - Accessibility and RTL QA.
   - Admin tools, monitoring and alerts, a success-metrics dashboard, a backup
     restore drill, and a load test of sync.
   - Help/FAQ, feedback, and the rate-app prompt.
   - Production release with a staged rollout.
8. **v1.1**: one feature per sub-phase, each with its own plan, tests, and
   release. Default order (I may change it):
   1. team books: invites, approvals, roles, removal and purge; FCM tickles,
      activity and security push; account deletion and sign-out with shared
      books
   2. multi-currency: rates service, cross-currency transfers, foreign spending
   3. XLSX and PDF export (Urdu-safe)
   4. notification auto-entry
   5. SMS auto-entry (only after Google Play approves)
   6. AI gateway + AI entry
   7. statement import
   8. AI assistant
   9. split books + settle-up
   10. subscriptions
   11. cash-flow forecast

   **iOS release** (App Store, Sign in with Apple, iOS build tooling) is its
   own sub-phase. It starts once I have an iPhone, and I'll choose its position
   then. Team books stay first.
9. **Later**: [later] features, prioritized with me.

## How Each Phase Runs (Phase 1 onward)
1. **Resume**: read `docs/PROGRESS.md`, this phase in `docs/PLAN.md`, and the
   relevant spec sections.
2. **Plan**: in plan mode, list the phase's tasks, files, tests, and risks.
   Wait for my OK.
3. **Build**: domain logic test-first, using the shared test vectors for money,
   time, recurrence, report rules, and merging. Then server and sync, then UI
   built from design-system components.
4. **Verify**: meet the Definition of Done below. Run everything yourself.
5. **Document**: update `PROGRESS.md`, the Commands section, `contracts/`, and
   ADRs.
6. **Commit and push**:
   - Commit on a branch named `phase-N-short-name`, using Conventional
     Commits.
   - Push the branch so GitHub Actions runs. Push work in progress too
     whenever you want CI to check it.
   - Never force-push, and don't merge into `main` unless I ask.
   - If no GitHub remote is set up yet, list it under Setup required.
7. **Report** in the format below, then wait for me to say "continue".

## Definition of Done (Phase 1 onward)
- **Scope**: the phase's acceptance criteria in `docs/PLAN.md` are met.
- **CI**: GitHub Actions is green on the pushed branch.
- **Backend**:
  - Builds with warnings as errors; `dotnet format --verify-no-changes` passes.
  - All unit, integration (Testcontainers), architecture, and authorization
    tests pass.
- **Mobile**:
  - `flutter analyze` is clean and code is formatted.
  - Unit, widget, and golden tests pass, plus integration tests for this
    phase's flows.
- **Shared rules**: both stacks pass every shared test vector.
  Domain/application test coverage ≥ 90%.
- **Environment and migrations**:
  - `docker compose up` works.
  - Server migrations and Drift migrations apply both to an empty database and
    to the previous phase's schema.
- **Contracts**: `contracts/` is updated (OpenAPI regenerated, sync protocol,
  test vectors). Any change to `contracts/openapi.json` regenerates mobile's
  DTOs (`dart run swagger_parser` in `mobile/`) in the same commit.
- **Security**: new endpoints and synced entities have authorization tests,
  and there's no PII in logs.
- **Design**: new UI uses design-system tokens and components, and new
  components appear in the component gallery.
- **Analytics**: new flows send their events from `docs/PLAN.md` (names and
  allowed properties only), and nothing is sent without consent.
- **Localization**:
  - Every new user-facing string exists in English and Urdu. Machine-drafted
    Urdu is listed in `PROGRESS.md` for review.
  - Layouts are checked in RTL.
- **Offline**: features work offline unless the spec says otherwise.
- **Dependencies**: each new one is listed in `PROGRESS.md` with version,
  license, and reason.
- **Unverified items**: anything you couldn't verify here (an iOS build
  without macOS, a real device, store setup) is listed with manual steps for
  me.

## Phase Report Format
1. What was built, by spec feature ID (F1, F2, …).
2. How to verify it: commands and manual steps.
3. Decisions made, with links to ADRs.
4. **Setup required** from me.
5. Risks and known issues.
6. What the next phase does.

Ask questions as one numbered list, not one at a time.

## Rules
- **Spec**: follow it. A deviation needs my approval and an ADR.
- **Ask me first before**:
  - adding a paid service, or a dependency without a permissive license
  - changing the stack, the domain rules, or sync semantics
  - anything irreversible
- **No TODOs or stubs**, except for external credentials. Read those from
  config, never hardcode fake values, and list them under Setup required.
- **Secrets**: never commit them. Use user secrets or environment variables,
  git-ignore `.env` files, and provide `.env.example`.
- **APIs**: don't invent them. Check the docs or source for the pinned version,
  and say so when you're unsure.
- **Tests and lints**: never weaken a test, lint rule, or analyzer setting to
  get green. Fix the cause, or explain and ask.
- **Money**: never float or double. Use only the shared Money type and rounding
  helpers (spec §8.1).
- **Time**: never read the system clock in domain code. Inject `TimeProvider`
  or a clock (spec §8.2).
- **Data access**: always scoped by book membership. `IgnoreQueryFilters` only
  in the admin module, with a comment.
- **Ledger writes** go through sync, never ad-hoc CRUD endpoints (spec §10).
- **Logs, analytics, crash reports**: never include tokens, passwords, amounts,
  notes, payees, custom names, or notification/SMS text.
- **Libraries**: prefer boring, well-maintained ones. Fewer dependencies is
  better.
- **This file**: keep it lean. Details belong in `docs/`.

## Conventions
- **Backend**: nullable reference types; warnings as errors; analyzers on;
  records for DTOs; `CancellationToken` through every async path;
  `TimeProvider` for time; folders by module, then feature.
- **Flutter**: strict lints (`very_good_analysis`, or `flutter_lints` with
  strict options); `dart format`; feature-first folders; no business logic in
  widgets; generated code handled per spec §18 D17.
- **API**:
  - JSON is camelCase.
  - Money is `{ "amountMinor": 12345, "currency": "PKR" }`. Rates are decimal
    strings.
  - Dates are ISO 8601; transaction dates are local `YYYY-MM-DD`.
  - Errors are ProblemDetails with a stable `code`.
- **Git**: Conventional Commits (`feat:`, `fix:`, `test:`, `refactor:`,
  `chore:`, `docs:`); one branch per phase.
- **ADRs**: `docs/decisions/NNNN-short-title.md` with Context, Decision,
  Consequences.
