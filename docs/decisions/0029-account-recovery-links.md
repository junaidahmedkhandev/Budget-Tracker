# 0029. Account recovery links: reverting an email change, cancelling a deletion

Status: Accepted (owner, 2B plan Q1–Q3, 2026-12-07) · The email-change revert is built in 2B1 push 4; the deletion cancel comes in 2B2 · Changes: PLAN §7, §10.2, §10.3

## Context
Someone who holds a session and knows the password can do two things the real owner can't undo with
Forgot password alone:
- **Change the address to their own.** Once they confirm it from their inbox, Forgot password goes to
  them, and the real owner has no way back.
- **Delete the account.** It's purged 30 days later.

SPEC F37 and PLAN §10.2 required re-authentication for both, but that doesn't help when the attacker
knows the password.

## Decision
- **Email change: a 7-day "this wasn't me" link** in the `email_changed` notice to the **old** address.
  - It's bound to a random `revert_stamp` kept with the change (`identity.email_changes`) and to the old
    address, **not** to the account's security stamp. Otherwise the attacker could kill it by changing
    the password, which rotates the stamp.
  - Using it, in one transaction:
    - restores the old address (verified) and rotates the stamp
    - **removes the password and every Google link** (the attacker may have set or linked them)
    - ends every session (`email_reverted`)
    - deletes the account's change records and any pending change
    - sends a password-reset link to the restored address
  - The account then has no way in except that link, which only the real inbox receives.
  - If another account has taken the old address meanwhile, the answer is `409 email_address_taken`.
- **Deletion: a "Keep my account" link** in the "deletion scheduled" email.
  - It lasts until the purge and is bound to the stamp and the address.
  - It restores the account and sets a new password through the link, because whoever deleted it may
    know the old one.
  - It also removes the Google links that aren't inbox-proven, like every emailed-link password set.
  - Built in 2B2. Its plan also decides the case the owner raised: an attacker who changed the address
    deletes the account within the 7-day revert window, so the "Keep my account" link goes to the
    attacker. Either the revert link works on a deactivated account and cancels the deletion, or the
    deletion email also goes to the previous address while its revert is valid.

## Consequences
- An email change by someone else can be undone for 7 days by whoever controls the old inbox. After that,
  only support can help.
- Reverting leaves the account with no password or Google sign-in until the reset link is used; the app
  (2C) and the website's `/revert-email` page (2F) say so.
- Two more website pages: `/revert-email` (2F) and `/restore-account` (2F, for 2B2's link).
- The purge (2B2) deletes `email_changes` rows with the account, and the retention job deletes them after
  7 days.
