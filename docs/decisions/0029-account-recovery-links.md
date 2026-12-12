# 0029. Account recovery links: reverting an email change, cancelling a deletion

Status: Accepted (owner, 2B plan Q1–Q3, 2026-12-07; extended by the 2B2 plan, 2026-12-09) · The email-change revert is built in 2B1 push 4; the deletion cancel, the revert cancelling a deletion and the resent link in 2B2 · Changes: PLAN §7, §10.2, §10.3, §10.4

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
  - **The old address is reserved for the account while its change record lasts** (7 days), whatever
    the account's state: registering it creates nothing and sends nothing (the same 202), a Google
    sign-up with it is refused (`auth_link_requires_sign_in`), and another account's change to it counts
    as taken. So nobody can take it to block the revert (owner's review of 2B1 push 4); a per-address
    lock closes the race with a register during the confirm. `409 email_address_taken` remains only as a
    guard.
- **Deletion: a "Keep my account" link** in the "deletion scheduled" email (built in 2B2).
  - It lasts until the account's **`purge_after`** (its expiry is that moment exactly, not "until the purge
    runs"), and is bound to the stamp and the address. A later deletion's new stamp kills it.
  - It restores the account and sets a new password through the link, because whoever deleted it may
    know the old one.
  - It also removes the Google links that aren't inbox-proven, like every emailed-link password set.
  - It keeps the account's `email_changes` rows, so the old address's revert still wins over it.
- **The revert cancels a deletion** (2B2 plan, item 1). An attacker who changed the address and deleted the
  account within the 7-day revert window gets the "Keep my account" link. So the revert link also works on a
  deactivated account until `purge_after`, and cancels the deletion. In either order the owner wins: after the
  attacker's restore, the revert still removes the password, every Google link and every session; after the
  owner's revert, the attacker's restore link is `token_invalid`. Sending the deletion email to the previous
  address instead was rejected: its link would restore the account under the attacker's address, which Forgot
  password could then take back.
- **`email_changed` reaches a deactivated account** (2B2): the dispatcher sends it whatever the account's state,
  so a deletion right after the confirm can't stop the revert link reaching the old address.
- **A fresh "Keep my account" link from register and forgot** (owner, 2B2 item 7). Anyone can register
  someone else's address (no inbox proof is needed), re-authenticate with their own password and delete the
  account at once; the real owner then can't register, reset or use Google with the address for 30 days, and
  their only way back would be the one deletion email, maybe in spam. So register and forgot on a deactivated
  account resend the deletion email (without the "deleted from this device" line) to its address. The answer is
  the same 202, and the shared per-address limit is unchanged.

## Consequences
- An email change by someone else can be undone for 7 days by whoever controls the old inbox. After that,
  only support can help.
- Reverting leaves the account with no password or Google sign-in until the reset link is used; the app
  (2C) and the website's `/revert-email` page (2F) say so.
- Two more website pages: `/revert-email` (2F) and `/restore-account` (2F, for 2B2's link).
- **2B2 keeps `email_changes` rows through a deactivation and a restore** (the 2B plan said deactivation
  deletes them): the reservation and the revert's cancelling of a deletion rely on them until they expire.
- A deleted account's address stays unusable by anyone else until `purge_after`; its owner gets it back through
  the restore link (resent by register or forgot) or the revert.
- The purge (2B2) deletes `email_changes` rows with the account, and the retention job deletes them after
  7 days.
