# 0004. Product analytics: PostHog Cloud EU, opt-in and anonymous

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 D8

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
