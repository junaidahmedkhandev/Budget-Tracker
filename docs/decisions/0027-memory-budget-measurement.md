# 0027. Memory budget: what is measured, and the numbers

Status: **Accepted** (owner, 2026-12-05, with changes: units in MiB, an estimated release-build peak
for the scenario, the Dart heap measured, two carried-forward items) · Changes: PLAN §3.4 (the memory
budget table and how it's measured), `mobile/tool/memory_check.ps1`, `MemoryBudget.scenarioMaxRssBytes`

**Units.** Memory is in **MiB** (1 MiB = 1,024 KiB = 1,048,576 bytes). `dumpsys meminfo` reports KiB
(it prints "kB"), and `memory_check.ps1` divides by 1,024. The old PLAN §3.4 table said "MB", but the
tool always divided by 1,024, so those numbers were MiB in practice. File sizes (APK entries) are in MB
(10⁶ bytes) where they appear.

## Context
PLAN §3.4 set the memory budget before anything was measured (ADR-0026): measured on a **profile**
build, total PSS on Home after a cold start ≤ 110, peak PSS in the memory scenario ≤ 150, peak RSS
inside the app ≤ 220, Dart heap ≤ 40. The first measurement on the development phone (Phase 1 stop
point 2, `memory_check.ps1`) was far over: Home 181.7 MiB, scenario peak 228.8 MiB PSS and 264 MiB RSS.
ADR-0026 says to stop and ask before changing the numbers or the design. The owner agreed that Home
should be measured on the **release build after Android compiles it**, since that's what users run,
and asked for evidence first.

**Phone.** Redmi Note 11 (Android 13, Snapdragon 680, 6 GB, 1080 × 2400 at 440 dpi), the development
phone. Its numbers are optimistic for the 1–2 GB phones the budget is for: Android doesn't squeeze an
app on a 6 GB phone. The 720p runs use `adb shell wm size 720x1600` and `wm density 293` (the same
layout width, about 393 dp, with 44% of the pixels), always reset afterwards; MIUI allows this only
with "USB debugging (Security settings)" on.

**Method.** Release build (dev flavor), `adb shell cmd package compile -m speed-profile -f`, then cold
starts with `am start -W`, 8 s on Home, `dumpsys meminfo`. Nine runs at 1080p (three sets of three) and
three at 720p. The scenario is `integration_test/memory_scenario_test.dart` under `flutter drive
--profile` (it can't run on a release build: it needs the VM service), with `dumpsys meminfo` sampled
every second; the table shows the sample with the highest total PSS.

**Home after a cold start, release build after compile (MiB):**

| | Total PSS | Native Heap | Dalvik | Java Heap | Code | Graphics | Stack | Private Other | System | Total RSS |
|---|---|---|---|---|---|---|---|---|---|---|
| 1080p, the median run of 9 (total range) | **113.1** (109.0–127.2) | 18.0 | 1.3 | 1.9 | 21.0 | 45.8 | 0.6 | 13.4 | 12.3 | 201.0 |
| 720p, the median run of 3 (total range) | **87.3** (87.2–95.1) | 17.7 | 1.3 | 1.9 | 20.2 | 24.6 | 0.7 | 13.0 | 9.2 | 178.8 |

Each row is one whole run (the median by total PSS), so its parts add up. The first cold start after
installing or compiling is the highest of each set (115–127 MiB at 1080p, 95 MiB at 720p); the next ones
settle. Cold start (`am start -W`): 0.44–0.71 s at 720p, 0.44–1.82 s at 1080p.

**Peak of the profile memory scenario (just installed by `flutter drive`, not compiled; MiB):**

| | Total PSS | Native Heap | Dalvik | Java Heap | Code | Graphics | Stack | Private Other | System | Total RSS | Peak RSS in the app |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1080p | **218.5** | 31.2 | 6.7 | 10.0 | 52.2 | 58.2 | 1.1 | 46.9 | 18.8 | 312.6 | 251 |
| 720p | **188.9** | 30.5 | 6.7 | 10.1 | 48.4 | 31.4 | 1.2 | 49.3 | 18.1 | 278.4 | 241 |

RSS inside the app by step (720p, MiB): Home 200; round 1: destinations 215, Urdu 222, dark 222,
gallery 232; rounds 2 and 3 stay at 234–235. Memory levels off after round 1, so no leak is seen across
rounds. The peak comes in the dev-only component gallery at 2× text.

**Estimated release-build peak of the scenario (an estimate, not a measurement).** The scenario can only
run on a just-installed profile build, so its 210 MiB alarm is not what users use. To estimate what a
user's compiled release build would reach, take the gap between the two builds on Home at the same
screen size and subtract it from the scenario's peak:

| Home after a cold start, 720 × 1600, median run | Total PSS |
|---|---|
| Profile build, just installed (`run-from-apk`, not compiled; the state the scenario runs in) | 149,226 KiB = 145.7 MiB |
| Release build after `compile -m speed-profile` | 89,361 KiB = 87.3 MiB |
| **Gap** | **59,865 KiB = 58.5 MiB** |

The gap by part (profile minus release, KiB): Code +34,320, Private Other +13,124, Java Heap +8,792,
System +5,249, Stack +292, Graphics +28, Native Heap −1,940. It's the build and its install state
(code not yet compiled by ART, the profile build's service and tracing support), not the screen.

Scenario peak at 720p, profile build: 193,445 KiB (188.9 MiB). **Estimated release-build peak:**
193,445 − 59,865 = 133,580 KiB ≈ **130.4 MiB**. With the re-measured peak below (194.8 MiB), the same
subtraction gives about 136.3 MiB. The estimate assumes the gap at the scenario's peak equals the gap
on Home; the code mapped at the peak can differ, so treat it as ±10 MiB.

**Dart heap during the scenario (measured, automated).** `test_driver/memory_driver.dart` samples the
app's isolate group through the VM service (`getIsolateGroupMemoryUsage`, `vm_service` 15.4.0) every
250 ms while the profile scenario runs at 720 × 1600; the group holds the UI isolate and the database
isolate. Peak used **22.9 MiB** (budget 40), peak capacity 25.6 MiB, external 0 MiB, 251 samples
(2026-12-05). The peak is in the dev-only gallery at 2× text.

**What the numbers show.**
- **Graphics is the screen.** `EGL mtrack` is 39.1 MiB at 1080p and 18.4 MiB at 720p: about four
  full-screen 32-bit buffers either way (Impeller on Vulkan). Going to 720p saves 21.2 MiB of PSS on Home;
  everything else barely moves. The 1–2 GB phones the budget is for mostly have 720p-class screens.
- **The profile build isn't what users run.** On Home at 1080p, the just-installed profile build read
  178.6 MiB, the same build after compile 150.7–151.3 MiB, and the compiled release build 109.0–127.2 MiB.
  Code is 44.3 MiB in the first and 20–30 MiB in the last.
- **Home varies by about ±5 MiB between sets**, mostly in Code (20.2 MiB in the first 720p set, 25.9 MiB
  in the re-measurement), with ART's compile state.
- **Biggest items we control, and cheap reductions** (named only; none made):
  1. **Graphics, 18–39 MiB of `EGL mtrack` on Home**: the Impeller backend. Flutter 3.50.1 reads
     `io.flutter.embedding.android.ImpellerBackend` from the manifest, allowed in release
     (`FlutterEngineFlags.java`), so `opengles` instead of Vulkan is a one-line test. Its memory and
     frame times are unmeasured; Vulkan is Flutter's default for a reason (the 32-bit run used OpenGLES
     and looked normal). **Carried forward to Phase 7**, with a frame-time benchmark.
  2. **Code, 20–30 MiB on Home**: `libflutter.so` (11.3 MB) and `libapp.so` (7.7 MB) are mapped from the
     APK. Building with `--split-debug-info` and `--obfuscate` makes `libapp.so` smaller, and Sentry
     needs the split symbols to symbolicate reports; the memory effect is unmeasured. **Carried forward
     to Phase 2**, with Sentry symbol upload.
  3. **Dart heap**: 22.9 MiB at the scenario's peak, in the dev-only gallery at 2× text, which no user
     sees; real screens are measured as they arrive.
  4. **Image cache**: limit 24 MiB (12 MiB on a low-RAM or ≤ 2 GB phone). It holds nothing today (no
     images until Phase 4), so lowering it saves nothing now; it matters for receipts.
  5. **Sentry**: `SentryNdkPreloadProvider` loads the native library at process start even without a
     DSN (merged manifest). `libsentry.so` is 0.9 MB, so removing it saves little and costs early
     native crash capture. Not worth it.
  6. **Fonts**: Inter 0.9 MB, Nastaliq 0.7 MB and Naskh 0.3 MB uncompressed; `.ttf mmap` PSS was
     1.2 MiB in the profile build. Small.
  7. **The database isolate**: SQLite's page cache is capped at 2 MiB per connection (PLAN §3.4); its
     Dart heap is inside the 22.9 MiB above, and its native memory can't be separated in
     `dumpsys meminfo`. Expected small.

## Decision
1. **Home budget**: total PSS on Home after a cold start **≤ 110 MiB**, measured on the **release build
   after `cmd package compile -m speed-profile`**, at **720 × 1600**: one cold start discarded, then the
   median of three. PLAN's number stays; the method changes. The 1080p figure is recorded each time for
   information, not judged.
2. **Scenario alarm** (a regression alarm on a just-installed profile build, not what users use): the
   memory scenario at 720 × 1600, peak total PSS **≤ 210 MiB** and peak RSS inside the app **≤ 265 MiB**
   (188.9 MiB and 241 MiB when set, plus about 10%). These replace PLAN's 150 and 220. The estimated
   release-build peak (about 130 MiB, above) is the figure to compare with what users run. When a phase
   grows the scenario, the new baseline and alarm are proposed to the owner at that phase's review; a
   rise without a new scenario step is a regression to explain.
3. **Dart heap ≤ 40 MiB** (unchanged), now measured automatically during the scenario by
   `test_driver/memory_driver.dart`. The image cache limits and the SQLite settings are unchanged.
4. **The real check stays before release** (ADR-0026 amendment): the release build on a 1–2 GB phone with
   a 720p-class screen, where Android's memory pressure is real.
5. **Carried forward, not now**: `--split-debug-info` and `--obfuscate` with Sentry symbol upload in
   Phase 2; the Impeller OpenGLES test, with a frame-time benchmark, in Phase 7.

## Consequences
- `memory_check.ps1` (done): it builds, installs and compiles the release APK; measures Home at the
  phone's screen (for information) and at 720 × 1600 (judged); runs the profile scenario at 720 × 1600
  with `memory_driver.dart`; reports everything in MiB with a breakdown; resets the size and density in
  a `finally`; and stops if the size didn't apply. On MIUI that needs "USB debugging (Security
  settings)". `MemoryBudget.scenarioMaxRssBytes` is 265 MiB.
- The 720p results are a simulation on a fast phone: the same pixels as a low-end screen, but not its
  GPU driver or memory pressure.
- Numbers from this phone are optimistic; they set the trend between phases, not the verdict.

## Measurement with the accepted method (2026-12-05, `memory_check.ps1`, development phone)
Within the budget and the alarms:

| Measure | Result (MiB) | Budget or alarm (MiB) |
|---|---|---|
| Home, release after compile, 720 × 1600, total PSS (median of 3; runs 92.9, 92.5, 92.8) | **92.8** | budget 110 |
| Home, release after compile, 1080 × 2400 (information; runs 105.4, 106.0, 115.4) | 106.0 | — |
| Scenario peak total PSS (profile, 720 × 1600) | **194.8** | alarm 210 |
| Scenario peak RSS inside the app | **242** | alarm 265 |
| Scenario peak Dart heap used (VM service) | **22.9** | budget 40 |

Home breakdown at 720 × 1600 (MiB): Java Heap 1.9, Native Heap 17.7, Code 25.9, Stack 0.6, Graphics 24.6,
Private Other 14.3, System 7.7. Scenario peak: Java Heap 10.1, Native Heap 31.4, Code 54.1, Stack 1.1,
Graphics 31.4, Private Other 51.6, System 15.1. Cold starts 0.45–0.81 s.
