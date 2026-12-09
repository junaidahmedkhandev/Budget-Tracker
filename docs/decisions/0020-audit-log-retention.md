# 0020. Security audit log: 12 months, pseudonymized on account purge

Status: Accepted (owner, 2026-12-02, Phase 0 review; built and extended in 2B2, 2026-12-09) · Changes: SPEC §14 (Retention, added at Phase 0 approval), PLAN §7 (retention jobs), §10.2, §15.3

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
  - When a deleted account is purged (30 days after deletion), the purge job generates one new UUID for
    that account: a v7 (PLAN §6.12's rule for new IDs), whose time part is the purge time, which the
    `account_purged` event records anyway, and whose 74 random bits can't be linked back (2B2).
  - It then replaces every `actor_id` and `target_id` equal to the account's user ID with that UUID, and the
    ID anywhere in those rows' `details` (2B2: `refresh_reuse_detected` keeps the user ID in `details.user_id`).
  - **A user ID goes in `details` only under the key `user_id`** (the rule on `AuditEvent`), so the purge finds
    the account's rows by `actor_id`, `target_id` and `details->>'user_id'`, all indexed, never by a text search
    of every row. Its lookups use exactly the partial indexes' expressions. A leftover scan over every table of
    every schema checks that nothing else names the ID.
  - No mapping between the two is stored.
  - Events from the same account still group together for an investigation, but nothing links them back
    to the person.
  - The rows are then deleted at the normal 12-month limit.
- It runs in the same database transaction as the rest of the purge, one transaction per account; an account
  that fails rolls back alone and is tried again on the next run.
- **No user ID in job arguments** (2B2): the purge and retention jobs take no arguments (the purge sweeps every
  account past `purge_after`), and a failure is logged by exception type and SQLSTATE only, so no ID reaches
  Hangfire's stored jobs, the logs or Sentry.
- **The late-write guard** (owner's review of 2B2 push 3): a path that reads an account without locking it and
  then writes an audit or outbox row about it (register and forgot on a deactivated address, a failed login)
  first locks the account's row `FOR KEY SHARE` in its own transaction, and writes nothing if the row is gone.
  Otherwise a purge committing between the read and the write would leave a row naming the real ID that the
  purge never pseudonymizes: an audit row for 12 months, or an outbox row until retention. If the writer holds
  the lock first, the purge (`SKIP LOCKED`) skips the account until its next run; if the purge holds it first,
  the writer waits, then finds no row. An email-change request to an address a deactivated account holds doesn't
  lock that account (two accounts changing to each other's addresses could deadlock); it just tells only an active
  holder. Every other write about an account either holds its row lock (Google sign-in, restore, revert, verify,
  reset, the email-change confirm, deletion) or needs an active session or account (refresh, re-auth, sessions,
  `/v1/me`, resend).

## Consequences
- The privacy policy (Phase 7) and the data inventory (PLAN §15.3) state 12 months and the
  pseudonymization.
- Phase 2 tests:
  - the purge pseudonymizes the account's events and keeps the grouping
  - the retention job deletes rows older than 12 months, using `FakeTimeProvider`
- Backups can still hold the original rows for up to 60 days after the purge (ADR-0013).
