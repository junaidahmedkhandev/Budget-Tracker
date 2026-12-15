# 0030. Google Play services libraries for Google sign-in on Android

Status: Accepted (owner, 2C push 5, 2026-12-14) · Amends: ADR-0014 (an exception to the PLAN §4.1
allowlist) · Changes: PLAN §4.1 and §4.3's `google_sign_in` row, PROGRESS "Dependencies added"

## Context
Google sign-in on Android (SPEC F2, PLAN §10.2, 2C plan §8) uses `google_sign_in` 7.2.0 (BSD-3-Clause),
whose Android implementation `google_sign_in_android` 7.2.20 (BSD-3-Clause) signs in through Credential
Manager. That plugin's Gradle build brings in Google libraries that aren't under a PLAN §4.1 licence:
`googleid`, `play-services-auth` and the Play services libraries they depend on. They are under Google's
**Android Software Development Kit License** (https://developer.android.com/studio/terms.html), not an
open-source licence. Sign in with Google through Credential Manager can't run without them. The only
alternative, AppAuth (Apache-2.0), signs in through a browser tab with a different kind of OAuth client,
and would change the approved plan and the server's `azp` and `aud` rules.

The full list was read on 2026-12-14 from `./gradlew :app:dependencies --configuration
devReleaseRuntimeClasspath` (in `mobile/android`), with each library's licence taken from its POM in the
local Gradle cache. 81 libraries resolve. Every one not under a PLAN §4.1 licence:

| Library | Version | Licence (POM) | Brought in by |
|---|---|---|---|
| `com.google.android.libraries.identity.googleid:googleid` | 1.2.0 | Android Software Development Kit License | `google_sign_in_android` |
| `com.google.android.gms:play-services-auth` | 22.0.0 | Android Software Development Kit License | `google_sign_in_android` (and `credentials-play-services-auth`'s 21.1.1, raised to 22.0.0) |
| `com.google.android.gms:play-services-auth-api-phone` | 18.0.2 | Android Software Development Kit License | `play-services-auth` |
| `com.google.android.gms:play-services-auth-base` | 18.0.10 | Android Software Development Kit License | `play-services-auth` |
| `com.google.android.gms:play-services-auth-blockstore` | 16.4.0 | Android Software Development Kit License | `play-services-auth` |
| `com.google.android.gms:play-services-base` | 18.5.0 | Android Software Development Kit License | the Play services libraries above |
| `com.google.android.gms:play-services-basement` | 18.9.0 | Android Software Development Kit License | the same |
| `com.google.android.gms:play-services-fido` | 21.0.0 | Android Software Development Kit License | `play-services-auth`, `credentials-play-services-auth` |
| `com.google.android.gms:play-services-identity-credentials` | 16.0.0-alpha08 | Android Software Development Kit License | `androidx.credentials:credentials-play-services-auth` 1.6.0 (a stable AndroidX release that declares this alpha) |
| `com.google.android.gms:play-services-tasks` | 18.2.0 | Android Software Development Kit License | the Play services libraries above |

The four `io.flutter` artifacts (`flutter_embedding_release` and the three ABI engines, the engine of the
pinned Flutter 3.50.1) have no licence in their POMs. They are Flutter's own engine, under BSD-3-Clause
(the Flutter SDK's and engine's `LICENSE` files), and were in the build before this change. Every other
library's POM says Apache-2.0 (AndroidX, Kotlin, kotlinx, Guava's `listenablefuture`, and others) or MIT.

## Decision
- **Allowed** (owner, 2026-12-14): the libraries in the table, under the Android Software Development
  Kit License, **only** as `google_sign_in_android` brings them in, unmodified, from Google's Maven
  repository (`google()` in `mobile/android/settings.gradle.kts`; Gradle's cache records them under the
  same repository as AndroidX, not Maven Central). Checked on 2026-12-14:
  - every one of them sits under `project :google_sign_in_android` in the dependency tree, and nothing
    else brings them in;
  - our own code doesn't use them: no Kotlin in `mobile/android/app/src` imports them (only Flutter's
    generated `GeneratedPluginRegistrant` registers the plugin), and the Dart side calls only
    `package:google_sign_in` (`lib/core/auth/google_id_tokens.dart`).
- **A newer version** of these same libraries is covered only while its licence stays the Android
  Software Development Kit License; the new version is recorded in PROGRESS's dependencies.
- **Any other Android (Gradle) library** outside the PLAN §4.1 allowlist still needs the owner's approval
  first, and an ADR.
- **Google sign-in needs Google Play services on the phone.** Email and password sign-in don't: they use
  only the app's own API client. On a phone without Play services, or with an unusable version, Credential
  Manager reports a provider-configuration or "unsupported" failure; `google_sign_in_android` maps both to
  `providerConfigurationError`, and the app shows "Google sign-in isn't available right now. Please try
  again later." (`errorAuthProviderUnavailable`, `ApiProblem.googleUnavailable`) under the Google button,
  with email and password still on the same screen. Read from the plugin's source, not seen on a phone
  without Play services (PROGRESS, unverified items).

## Consequences
- **A gap in CI's licence gate**: it checks NuGet packages (`nuget-license`) and Dart packages
  (`very_good_cli packages check licenses`) only, not Android (Gradle) libraries. A plugin update could
  bring in a new Android library under another licence without CI noticing. Until a Gradle licence check
  exists (an open item in PROGRESS, not built in 2C), each plugin update is checked by hand with the
  dependency-tree and POM steps above.
- The app keeps working without Play services, without Google sign-in. That matters for phones sold
  without Google services; the app's reach rules (ADR-0026) are unchanged.
- The Play services libraries add to the APK's size, as Java code only. **Checked on 2026-12-14** (push 5
  review): each of the ten AARs in the table, listed from the Gradle cache with `jar tf` (Android Studio's
  JBR), holds a `classes.jar` and no `.so` and no `jni/` folder; the dev debug APK built at stop B has no
  native library from them either (`jar tf` again: only `libflutter`, `libdartjni`, `libsentry`,
  `libsentry-android`, `libsqlite3mc` and, in a debug build only, Flutter's Vulkan validation layer). So the
  ABI and 16 KB checks are unaffected. The first check used `unzip -l`, which Git Bash on this PC doesn't
  have, with its errors hidden, so it read nothing (the owner caught it).
- The memory budget is re-measured on the phone at stop C, as every phase.
- Google's terms apply to these libraries as distributed in the app. Play's Data safety form (Phase 7)
  accounts for what Google sign-in shares: the account's name, address and picture, which Google's own
  consent prompt names.
