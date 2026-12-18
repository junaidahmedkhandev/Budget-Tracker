# 0026. Install on as many Android phones as possible

Status: Accepted (owner, 2026-12-02); amended 2026-12-05 (no emulators until release, see the end) ·
Changes: SPEC §2.2, §11 (Android), §15, §18 D15 · Amends: ADR-0014 (16 KB check scope), ADR-0017 (D15
reason)

## Context
The owner wants the app to install on as many Android phones as possible (Phase 1, 2026-12-02). Many
phones in Pakistan are older or entry-level devices with 1–2 GB of RAM, often Android Go editions, and
some lack a camera flash, autofocus, a fingerprint sensor or a SIM radio. Google Play hides an app from
every device that misses a required hardware feature or ABI, or whose Android version is below minSdk.
Some features become required without being declared: for example, the `CAMERA` permission implies
`android.hardware.camera` and `android.hardware.camera.autofocus`.

Checked on 2026-12-02, before deciding:
- **Flutter 3.50.1** builds release code for `android-arm` (armeabi-v7a), `android-arm64` (arm64-v8a) and
  `android-x64` (x86_64). These are its `DEFAULT_PLATFORMS` (`FlutterPluginConstants.kt`), and its
  Gradle plugin sets `abiFilters` to exactly these three, so a plugin can't add an x86 folder. 32-bit x86
  is no longer supported by Flutter (flutter/flutter#169884), so x86-only phones can't be reached. Its
  default `minSdkVersion` is 24 (`FlutterExtension.kt`).
- **`sqlite3` 3.9.2** (`source: sqlite3mc`) ships SHA-256-checked prebuilt `libsqlite3mc.so` for
  Android arm, arm64, x64 and ia32 (`lib/src/hook/asset_hashes.dart`).
- **`sentry_flutter` 10.7.0** uses `io.sentry:sentry-android` 8.66.0, whose `sentry-native-ndk` 0.17.6 AAR
  contains `libsentry.so` and `libsentry-android.so` for armeabi-v7a, arm64-v8a, x86 and x86_64. Its own
  `minSdkVersion` is 24.
  - Note (2026-12-18): `sentry_flutter` is now 10.8.0, with `sentry-android` 8.68.0 and `sentry-native-ndk` 0.17.7
    (Dependabot's #19, branch `build/deps-2026-12`).
- No other pinned package ships native code. The pure Kotlin and Java plugins run on every ABI.

## Decision
- **minSdk stays 24** (Android 7.0). It's raised only with a new ADR and the owner's approval. If a
  dependency needs a higher minSdk, the Gradle manifest merge fails the build, and Claude stops and asks.
- **Native code for three ABIs**: armeabi-v7a, arm64-v8a and x86_64. Play delivers one ABI per device
  from the App Bundle, so the download size target (SPEC §15) is per device.
- **CI checks the APK** (`mobile/tool/check_apk_abis.sh`, wired into `mobile.yml`):
  - every one of the three ABIs has a `lib/<abi>/` folder
  - each ABI folder has the same set of `.so` files, so no plugin is missing on one ABI
  - the release and profile builds contain `libflutter.so` and `libapp.so`
  - there's no other ABI folder (an extra one would make Play offer the app to devices it would crash on)
  - the same check runs on the AAB (`base/lib/<abi>/`)
- **No required hardware.** `AndroidManifest.xml` declares, with `android:required="false"`:
  - camera: `camera`, `camera.any`, `camera.autofocus`, `camera.flash`
  - biometrics: `fingerprint`, `biometrics.face`, `biometrics.iris`
  - `telephony` (the v1.1 SMS permissions would imply it), `wifi`
  - `touchscreen` and `screen.portrait`, so Chromebooks and devices with odd screens aren't excluded

  CI reads the built APK with `aapt2 dump badging` and fails if any feature is required, declared or
  implied. The only exception is `android.hardware.faketouch`, which Android implies for every app;
  the allowlist is `mobile/tool/allowed-required-features.txt`. Each feature is checked at runtime, and
  the app hides or replaces the option when the hardware is missing:
  - no camera: choose a photo or file instead
  - no biometrics: PIN only
  - no SIM: SMS auto-entry is hidden [v1.1]
- **Designed for 1–2 GB RAM phones.** PLAN §3.4 sets a memory budget and the rules that keep the app
  inside it. The budget is measured with a scripted scenario on:
  - a 1 GB Android 7.0 (API 24) emulator, which is the floor for both RAM and OS version
  - a 2 GB Android 16 (API 36) emulator
  - the reference phone

  The first measurement is at Phase 1 stop point 2 (Android Studio). After that it's re-measured every
  phase, as the scenario grows.
- **16 KB alignment (amends ADR-0014).** The check covers the 64-bit libraries (arm64-v8a, x86_64).
  Devices with 16 KB pages are 64-bit only, so 32-bit armeabi-v7a libraries aren't checked.

## Consequences
- The universal APK built in CI is larger than any single download: it carries three copies of each
  native library. Play users get the split for their ABI.
- 32-bit ARM code is built and tested in CI, but no 32-bit device or emulator runs it until someone tests
  on a 32-bit phone. Android Studio's emulators are x86_64 or arm64, so armeabi-v7a gets no emulator
  run. This is listed as an unverified item until then.
- Every new dependency with native code must ship all three ABIs. The ABI check catches a missing one,
  and the dependency review (ADR-0014) checks it first.
- Android 7.0 trusts an older set of root certificates. For example, Let's Encrypt's ISRG Root X1 was
  added only in Android 7.1.1. Dart's HTTP client uses the system store, so a server whose chain needs a
  newer root fails on Android 7.0. The API 24 emulator checks TLS to every endpoint we use: the staging
  API in Phase 4, and Sentry and PostHog when they're turned on. If one fails, its root is bundled for
  Dart's `SecurityContext` and the Android network security config (PLAN R20).
- Low-RAM phones kill background apps often. The flows that leave the app must survive the process being
  killed, for example the camera, the file picker and the share sheet: drafts are saved, and image_picker's
  lost-data recovery is used (Phase 4).
- The memory numbers are starting targets set before any measurement. If the Phase 1 skeleton already
  uses most of the budget, Claude stops and asks before changing the numbers or the design.

## Amendment (owner, 2026-12-05): no emulators until release
### Context
At Phase 1 stop point 2 the owner installed Android Studio and tests on their own phone over USB
debugging. They decided not to use emulators for now.

### Decision
- Until release, the memory budget (PLAN §3.4) and every device check run **on the owner's development phone
  only** (a Redmi Note 11 with 6 GB, so its numbers are optimistic; PROGRESS), at stop point 2 and at every phase review.
- These checks move to the unverified items in `docs/PROGRESS.md`. They must be done **before the v1
  release** (Phase 7), on a borrowed old phone or on emulators then:
  - the app starts and runs on Android 7.0 (API 24), the minSdk floor
  - the memory scenario stays within the budget on a 1 GB phone, and on a 2 GB phone with a current
    Android version
  - TLS to every endpoint we use works on Android 7.0 (R20). This was planned on the API 24 emulator
    against staging in Phase 4
- This replaces the emulator runs in PLAN §17.1 (memory, every phase), §19 Phase 1 criterion 11 and
  Phase 4 criterion 7 (TLS), §20 (stop point 2) and §21.2 until release. PLAN's text wasn't changed;
  this amendment wins where they differ. PLAN §19 Phase 7 criterion 4 (the memory scenario on the 1 GB
  API 24 emulator and the reference phone) still applies as written, or on a borrowed phone with the
  same Android version and RAM.

### Consequences
- Problems that only show on Android 7.0 or with 1 GB of RAM (an API missing on 24, a root certificate,
  the system killing the app under memory pressure) are found late, in Phase 7, not in the phase that
  causes them. The development phone's numbers set the trend in the meantime, and the CI checks (minSdk 24
  in the APK, the three ABIs, no required hardware) still run on every push.
- `minSdk` stays 24. Nothing in this amendment changes which phones Play offers the app to.
