# 0024. Reset a forgotten app PIN with the phone's screen lock (opt-out)

Status: Accepted (owner, 2026-12-02; Phase 0 review, and the consent step added at Phase 0 approval) ·
Changes: SPEC F4; PLAN §8 (device-local settings), §15.4, §18 (R18), §19 Phase 2

## Context
SPEC F4 defines the app lock: a PIN and/or biometrics, with attempt limits and backoff. Data is never
wiped. The first draft of PLAN §15.4 offered only two ways out after a forgotten PIN:
- **Signed-in users**: sign in again. Slow, and it needs a connection.
- **Guests**: restore a backup file. A guest without a recent backup could be locked out of their own
  data.

The phone's own screen lock already proves that the person controls the phone. But local_auth
3.0.2 has no "device credential only" mode (checked in its API docs on 2026-12-02). With
`biometricOnly: false`, the system prompt accepts the screen lock **and** any fingerprint or face
enrolled on the phone. On a phone shared by a family, the people who can unlock it may be the very
people the app lock is meant to keep out. So the user chooses, with that trade-off stated.

## Decision

**Availability.** The reset needs a secure screen lock on the phone. The app checks this with
`LocalAuthentication.isDeviceSupported()`. Phase 2 confirms on the reference phone that the check
returns false without a screen lock. No custom Kotlin is written; local_auth is the only platform code
involved.

**Asked once, when app lock is turned on.**
- After the user sets their PIN, and only if the phone has a screen lock, the app asks once:
  > **If you forget your PIN, allow resetting it with this phone's screen lock, fingerprint or face?**
  > Anyone who can unlock this phone could then reset your app PIN.
  >
  > [**Allow**] [Don't allow]
- **Allow** is the highlighted default. The user must tap Allow or Don't allow to continue. Back,
  tapping outside the dialog, and leaving the app don't answer it, and the question is shown again
  until it's answered.
- If the phone has no screen lock, the question isn't asked, and the setting is stored as off.
- The answer is stored as the device-local setting `app_lock.pin_reset_with_screen_lock` in
  `kv_settings`. It describes this phone, so it's never synced.

**Settings > App lock** has a switch: "Reset a forgotten PIN with this phone's screen lock". The same
one-line note appears below it.
- Turning it on or off takes effect immediately. Settings is only reachable while the app is unlocked.
- If the phone has no screen lock, the switch is disabled, with the text "Set a screen lock on this
  phone to use this."

**When the user forgets the PIN**, the lock screen's "Forgot PIN" option offers:
1. **Reset is on and the phone still has a screen lock**: "Use your phone's screen lock".
   - It calls `authenticate(localizedReason: …, biometricOnly: false, sensitiveTransaction: true,
     persistAcrossBackgrounding: true)`.
   - On success, the user sets and confirms a new PIN immediately. The failed-attempt counter and
     backoff reset, and the app unlocks.
   - Local data is untouched, nothing is downloaded, and it works offline.
   - If it's cancelled or fails, the lock screen stays and the options below remain.
2. **Reset is off, or the phone has no screen lock** (or option 1 didn't work):
   - **Signed-in user**: "Sign in again" (password or Google). This needs a connection.
     - **Same account** as the one that owns this phone's data: the user sets a new PIN and the app
       unlocks. Local data is kept, including changes not synced yet, so nothing is re-downloaded.
     - **A different account** never sees the old local data.
       - The app compares the user ID of the new sign-in with the owner's before it unlocks anything.
       - On a mismatch, it signs the new session out at once, revoking it on the server and
         discarding its tokens, and shows "This phone's data belongs to another account."
       - The old data stays locked, so the person has only the other recovery options.
   - **Guest**: "Restore from a backup file" (F31). It needs the backup's password, and it replaces
     this phone's data with the backup. The user then sets a new PIN.
   - **Anyone**: "Erase this phone's data and start again", as the last resort, behind two
     confirmations.
     - **Signed-in user**: if online, the app first tries to sync the pending changes, which can run
       while the app is locked.
       - If everything syncs, the confirmation says that nothing will be lost from the account.
       - If the sync fails, or the phone is offline, the confirmation says how many unsynced changes
         will be lost (for example "12 changes on this phone haven't been backed up and will be
         lost").
       - Synced data stays in the account.
     - **Guest**: the confirmation says that all of this phone's data will be lost.
     - This is the same outcome as clearing the app's data in Android settings, offered in the app so
       nobody has to find that.
   - The user can also keep trying PINs. Waits grow as in PLAN §15.4 (up to 1 h per attempt), and data
     is never wiped automatically.

## Consequences
- **The trade-off is the user's choice, made with the warning in front of them.** With reset on, the
  app lock protects against people who can't unlock the phone: a lost or stolen phone, or one handed
  over unlocked. It doesn't protect against someone who can unlock it. Such a reset is noticeable,
  because the owner's old PIN stops working. People on shared phones can say "Don't allow". (Risk R18.)
- **"Sign in again" has the same limit.** If the phone's Google account is shared, or another person can
  read the account's email (and so reset its password), that person can sign in again and unlock the
  data. The app lock protects against casual access. It doesn't protect against someone who controls
  the phone **and** its Google account or email. The privacy policy and the help page say so plainly.
- A guest with reset off and no backup can recover only by remembering the PIN. Otherwise their only
  option is to erase and start again. The prompt and the backup reminders (F3) make this visible.
- Strings (the question, the note, the Settings switch, the "Forgot PIN" options) exist in English and
  Urdu from Phase 2.
- **Phase 2 tests** use a fake `LocalAuthentication`:
  - The question is shown only when the phone has a screen lock. Allow is the highlighted default.
    Back and tapping outside don't answer it.
  - The Settings switch works, and is disabled without a screen lock.
  - Each "Forgot PIN" branch works: reset on (success, cancel, exception), reset off, no screen lock;
    guest restore; erase with two confirmations.
  - Signing in again to the same account keeps unsynced changes.
  - A different account is rejected: its session is revoked, and no old data is read or shown.
  - Before erasing, the app syncs when online. When the sync fails or the phone is offline, it shows the
    exact count of unsynced changes.
  - The flow is also checked manually on the reference phone.
