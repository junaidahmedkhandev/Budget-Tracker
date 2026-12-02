# 0024. Reset a forgotten app PIN with the phone's screen lock

Status: Accepted (owner, 2026-12-02, Phase 0 review) · Changes: PLAN §15.4, §18 (R18), §19 Phase 2; extends SPEC F4

## Context
SPEC F4 defines the app lock: a PIN and/or biometrics, with attempt limits and backoff. Data is never
wiped. The first draft of PLAN §15.4 offered only two ways out after a forgotten PIN:
- **Signed-in users**: sign in again. Because the lock can't be trusted after that, the local data was
  re-downloaded, which is slow and uses mobile data on a low-end phone.
- **Guests**: restore a backup file. A guest without a recent backup could be locked out of their own
  data.

The phone's own screen lock (PIN, pattern or password) already proves that the person controls the
phone.

## Decision
- The "Forgot PIN" option on the lock screen offers **"Use your phone's screen lock"** first, when
  `LocalAuthentication.isDeviceSupported()` returns true (local_auth 3.0.2).
- It calls `authenticate(localizedReason: …, biometricOnly: false, sensitiveTransaction: true,
  persistAcrossBackgrounding: true)`. The system prompt accepts the phone's screen lock.
- **On success:**
  - The user sets and confirms a new PIN immediately.
  - The failed-attempt counter and backoff reset.
  - The app unlocks. Local data is untouched, and no resync happens.
- **On cancel or failure**, the lock screen stays. The existing ways out remain as fallbacks:
  - signed in: sign in again, which resyncs the data
  - guest: restore a backup file
- This works offline, for guests and for signed-in users alike.

## Consequences
- **Trade-off.** local_auth 3.0.2 has no "device credential only" mode, as checked in its API docs on
  2026-12-02. With `biometricOnly: false`, the system prompt also accepts any fingerprint or face
  enrolled on the phone.
  - Anyone who can unlock the phone can therefore reset the app PIN.
  - The app lock still protects against people who can't unlock the phone: a lost or stolen phone, or
    one handed over unlocked. It doesn't protect against someone who knows the phone's screen lock.
  - Such a reset can be noticed, because the owner's old PIN stops working.
  - Logged as risk R18 in PLAN §18.
- **Options for the owner** (PLAN §21.1):
  - accept as is
  - add an app-lock setting, "Allow reset with the phone's screen lock", default on
  - accept only the device credential, using our own Kotlin in `core/platform/`:
    `BiometricPrompt` with `DEVICE_CREDENTIAL` on API 30+, and `KeyguardManager`'s
    confirm-credential intent on API 24–29. This adds platform code that needs a matching iOS
    implementation later.
- Phase 2 tests the flow with a fake `LocalAuthentication`: success, cancel, an exception, and an
  unsupported device that hides the option. It's also checked manually on the reference phone.
