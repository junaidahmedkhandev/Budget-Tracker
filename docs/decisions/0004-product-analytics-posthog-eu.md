# 0004. Product analytics: PostHog Cloud EU, opt-in and anonymous

Status: Accepted (owner, 2026-12-02); amended 2026-12-18 (our own client, below) · Changes: SPEC §18 D8

## Context
SPEC §2.6 needs activation, retention, habit, entry speed, quick-entry quality and backup adoption,
measured only for users who consent, using a random install ID and never any financial data. D8 ruled
out Google Analytics for Firebase and ad SDKs.

## Decision
- Use `posthog_flutter` (MIT) with PostHog Cloud EU (Frankfurt), on the free tier (1M events/month).
  Dev and staging have a separate project.
- The SDK is initialized **only after consent**. Settings can turn it off at any time; doing so deletes
  the install ID and stops the SDK.
- **Identity** is a random UUIDv4 install ID. It's separate from the sync device ID and never linked to
  the account. `identify` and `alias` are never called, so there are no person profiles.
- **Off:** autocapture, session replay, surveys and PostHog feature flags (remote config handles flags).
  IP capture is disabled in the project, and default device properties are stripped where the SDK allows.
- **Events and properties** are exactly those in PLAN §14.3, enforced by a sealed Dart type plus a test
  and a CI check.
- **Retention** is 12 months at most.
- **Sync conflicts per 1,000 changes** come from one daily aggregate server event (`sync_daily_stats`),
  with no user or install ID.

## Consequences
- Metrics cover consenting installs only, as the spec accepts.
- PostHog is listed as a processor in the privacy policy.
- To verify in Phase 2: that posthog_flutter 6.x is no longer experimental (otherwise use the latest
  5.x), and which default properties can be turned off.

## Amendment (owner, 2026-12-18): our own client on PostHog's capture API, not `posthog_flutter`

The decision above is kept as it was written. This amendment changes one part of it: **how** the app sends
events. PostHog Cloud EU, opt-in, the install ID, the event list and everything that's off stay as decided.

**Context** (checked in the 2D plan, 2026-12-18, on pub.dev, posthog.com and Maven Central):
- `posthog_flutter` 6.5.1 (MIT) is the latest; 6.x isn't marked experimental, but 6.0.0 is 24 days old and
  12 releases have followed it.
- No SDK option strips the default device properties. Only a `beforeSend` hook can, and it doesn't run for
  the events the native SDK starts itself (lifecycle, feature flags, identity, surveys).
- On Android the plugin asks for `com.posthog:posthog-android` as a version range (`[4.2.8,5.0.0)`), which
  resolves to whatever is newest at build time. That brings okhttp, okio, gson, curtains, kotlin-stdlib and
  three androidx libraries. Each would be checked by hand, because CI's licence gate doesn't cover Gradle
  libraries (ADR-0030), and each adds code that Home maps (6 MiB under its budget at 2C stop C2).
- "Nothing is created in the SDK before consent" would depend on a manifest flag (`AUTO_INIT=false`), and a
  host test could only fake our wrapper, not prove what the native SDK sends.

**Decision**
- The app sends events with **its own small client** in `lib/core/analytics`, over its own Dio instance, to
  PostHog's **capture v1** API: `POST https://eu.i.posthog.com/i/v1/analytics/events`, with the public project
  token as a Bearer token, a `batch` of events (UUIDv7 `uuid`, `distinct_id` = the install ID, `timestamp`),
  `options.process_person_profile: false`, `$geoip_disable: true`, and a gzipped body.
- It sends only PLAN §14.2's properties and each event's allowed ones (§14.3). There are no default device
  properties, because nothing adds them.
- Before consent the client doesn't exist: nothing is queued and no Dio instance is built. Events wait in a
  device-only Drift table, capped at 1,000.
- **Fallback**: if capture v1 changes, the legacy `POST https://eu.i.posthog.com/batch/` (`api_key` in the
  body, `$process_person_profile: false` as a property), which PostHog still supports. Only the transport
  changes.
- The project key (`phc_…`) is public and lives in `mobile/config/<flavor>.json` as `POSTHOG_PROJECT_KEY`;
  empty means analytics never starts. Personal keys (`phx_…`) and project secret keys are never used.
- **The PostHog project** (owner, 2026-12-18): eu.posthog.com, project "Kitaab dev", Free plan (one project,
  1-year retention, usage capped, no card); "Discard client IP data" on; web autocapture, heatmaps, web vitals
  and session replay off; nothing connected. The Free plan allows one project, so "Dev and staging have a
  separate project" becomes a Phase 4 decision (an open item in PROGRESS).

**Consequences**
- No new dependency: dio, uuid, Drift and `dart:io`'s gzip are already in the app. PLAN §4.3 keeps the
  `posthog_flutter` row, marked "Not used (2D)".
- The fake transport in the tests is the real boundary, so "nothing is sent before consent" is proven by host
  tests. PLAN §14.1's "lint/grep rule in CI" is a test that scans `lib/` for `capture(`, the transport and the
  host outside `lib/core/analytics`; CI runs it with `flutter test`.
- We maintain about 300 lines (queue, batching, retry) and follow the endpoint if PostHog changes it.
- Retention: the Free plan keeps data for 1 year, which meets "12 months at most".
- The one real event before Phase 4 is sent by the owner from the development phone (2D stop B). Tests and
  CI never send one.
