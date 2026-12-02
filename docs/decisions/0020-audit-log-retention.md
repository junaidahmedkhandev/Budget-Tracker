# 0020. Security audit log: 12 months, pseudonymized on account purge

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: SPEC §14 (Retention, added at Phase 0 approval), PLAN §7 (retention jobs), §15.3

## Context
SPEC §13 requires an audit log of security events: sign-ins, password and email changes, member
changes, deletions, and admin access to production data. SPEC §14 sets retention for other data but
not for this log. The privacy policy has to state a period. The events are needed to investigate
account takeovers and abuse, and those investigations sometimes happen months later.

## Decision
- **Retention.** `identity.audit_events` rows are kept for **12 months**. A daily retention job deletes
  rows whose `occurred_at` is more than 12 months in the past.
- **Content.** `details` holds only IDs, enums and counts, never PII (PLAN §7). That rule is unchanged
  and covered by tests.
- **Pseudonymization on account purge.**
  - When a deleted account is purged (30 days after deletion), the purge job generates one new random
    UUID for that account.
  - It then replaces every `actor_id` and `target_id` equal to the account's user ID with that UUID.
  - No mapping between the two is stored.
  - Events from the same account still group together for an investigation, but nothing links them back
    to the person.
  - The rows are then deleted at the normal 12-month limit.
- It runs in the same database transaction as the rest of the purge.

## Consequences
- The privacy policy (Phase 7) and the data inventory (PLAN §15.3) state 12 months and the
  pseudonymization.
- Phase 2 tests:
  - the purge pseudonymizes the account's events and keeps the grouping
  - the retention job deletes rows older than 12 months, using `FakeTimeProvider`
- Backups can still hold the original rows for up to 60 days after the purge (ADR-0013).
