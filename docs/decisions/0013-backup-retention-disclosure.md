# 0013. Disclose that deleted data can stay in backups for up to 60 days

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §14 (retention)

## Context
SPEC §14: deleted accounts are purged within 30 days, and "logs and backups: 30 days, so deleted data
ages out". Data purged on day 30 can therefore still sit in a backup or an object version taken before
the purge, for as long as that backup or version is kept.

## Decision
- The privacy policy says that deleted data can remain in encrypted backups for **up to 60 days** after
  the user deletes it: up to 30 days until the purge, plus up to 30 days of backup or version retention.
- **The actual settings stay within that bound:**
  - DigitalOcean database backups and point-in-time recovery: 7 days.
  - Spaces non-current object versions: expired after 30 days by a lifecycle rule (verify in Phase 4).
  - Logs: 30 days or less.
- Backups are never restored into production to recover data the user deleted.
- A restore drill runs on a fork, which is deleted afterwards.

## Consequences
- The wording goes into the privacy-policy draft in Phase 7, and the lawyer reviews it.
- If backup retention ever gets longer, this ADR and the policy must change together.
