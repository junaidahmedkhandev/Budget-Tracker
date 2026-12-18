# 0003. Crash reporting: Sentry, on by default

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D7, §2.3 (principle 3), §11, F33

## Context
SPEC D7 left the choice between Sentry and Crashlytics, and didn't say whether crash reporting needs
consent (analytics does). Crashlytics would bring Firebase into v1 only for this. Sentry has Flutter
and .NET SDKs (MIT), an EU data region, and release health, which gives the crash-free-sessions metric
(§2.6, §15). The owner decided: on by default, PII scrubbed, disclosed, and switchable in Settings.

## Decision
- Use Sentry (`sentry_flutter` 10.7.0, `Sentry.AspNetCore` 7.1.0) with an EU-region organization. Start
  on the free Developer plan. Dev, staging and production have separate projects.
  - Note (2026-12-18): `sentry_flutter` is now 10.8.0 (Dependabot's #19, branch `build/deps-2026-12`).
- In the app, crash reporting is **on by default**:
  - It's disclosed in the privacy policy, in one line on the onboarding analytics step, and next to the
    Settings toggle.
  - The toggle is a device-local setting, read before the SDK starts.
  - It isn't consent-based, so it isn't written as a ConsentRecord.
- **Scrubbing:**
  - `sendDefaultPii = false`, and no user context (no user ID or email).
  - `beforeSend` and breadcrumb filters remove request and response bodies, text-input values, and URL
    query strings.
  - Exception messages that could contain amounts or notes are replaced with their type name.
  - Tests check that no tokens, amounts or emails can reach a payload.
- The API uses the same denylist. Failed Hangfire jobs report to Sentry.

## Consequences
- The privacy policy and Play's Data safety form list "Crash logs and diagnostics", collected for app
  functionality, can be turned off, and not shared.
- The free plan allows 5,000 errors a month for 1 user. Anything beyond that is a paid decision for the owner.
- Firebase stays out of v1 entirely. It arrives with FCM in v1.1.
