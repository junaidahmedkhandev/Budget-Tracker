# 0027. Memory budget: what is measured, and the numbers

Status: **Proposed** (draft for the owner's approval, 2026-12-05). PLAN §3.4 is unchanged until it's
approved · Would change: PLAN §3.4 (memory budget table and how it's measured), `mobile/tool/memory_check.ps1`

## Context
PLAN §3.4 set the memory budget before anything was measured (ADR-0026): measured on a **profile**
build, total PSS on Home after a cold start ≤ 110 MB, peak PSS in the memory scenario ≤ 150 MB, peak
RSS inside the app ≤ 220 MB, Dart heap ≤ 40 MB. The first measurement on the development phone (Phase 1
stop point 2) was far over: Home 182 MB, scenario peak 229 MB PSS and 264 MB RSS. ADR-0026 says to stop
and ask before changing the numbers or the design. The owner agreed that Home should be measured on
the **release build after Android compiles it**, since that's what users run, and asked for evidence
first.

**Phone.** Redmi Note 11 (Android 13, Snapdragon 680, 6 GB, 1080 × 2400 at 440 dpi), the development
phone. Its numbers are optimistic for the 1–2 GB phones the budget is for: Android doesn't squeeze an
app on a 6 GB phone. The 720p runs use `adb shell wm size 720x1600` and `wm density 293` (the same
layout width, about 393 dp, with 44% of the pixels), always reset afterwards; MIUI allows this only
with "USB debugging (Security settings)" on.

**Method.** Release build (dev flavor), `adb shell cmd package compile -m speed-profile -f`, then cold
starts with `am start -W`, 8 s on Home, `dumpsys meminfo`. Nine runs at 1080p (three sets of three) and
three at 720p. The scenario is `integration_test/memory_scenario_test.dart` under `flutter drive
--profile` (it can't run on a release build: it needs the VM service), with `dumpsys meminfo` sampled
every second; the table shows the sample with the highest total PSS. Sizes in MiB, as
`memory_check.ps1` reports them.

**Home after a cold start, release build after compile:**

| | Total PSS | Native Heap | Dalvik | Java Heap | Code | Graphics | Stack | Private Other | System | Total RSS |
|---|---|---|---|---|---|---|---|---|---|---|
| 1080p, the median run of 9 (total range) | **113.1** (109.0–127.2) | 18.0 | 1.3 | 1.9 | 21.0 | 45.8 | 0.6 | 13.4 | 12.3 | 201.0 |
| 720p, the median run of 3 (total range) | **87.3** (87.2–95.1) | 17.7 | 1.3 | 1.9 | 20.2 | 24.6 | 0.7 | 13.0 | 9.2 | 178.8 |

Each row is one whole run (the median by total PSS), so its parts add up. The first cold start after
installing or compiling is the highest of each set (115–127 MB at 1080p, 95 MB at 720p); the next ones
settle. Cold start (`am start -W`): 0.44–0.71 s at 720p, 0.44–1.82 s at 1080p.

**Peak of the profile memory scenario (just installed by `flutter drive`, not compiled):**

| | Total PSS | Native Heap | Dalvik | Java Heap | Code | Graphics | Stack | Private Other | System | Total RSS | Peak RSS in the app |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1080p | **218.5** | 31.2 | 6.7 | 10.0 | 52.2 | 58.2 | 1.1 | 46.9 | 18.8 | 312.6 | 251 |
| 720p | **188.9** | 30.5 | 6.7 | 10.1 | 48.4 | 31.4 | 1.2 | 49.3 | 18.1 | 278.4 | 241 |

RSS by step (720p, MB): Home 200; round 1: destinations 215, Urdu 222, dark 222, gallery 232; rounds 2
and 3 stay at 234–235. Memory levels off after round 1, so no leak is seen across rounds. The peak comes
in the dev-only component gallery at 2× text.

**What the numbers show.**
- **Graphics is the screen.** `EGL mtrack` is 39.1 MB at 1080p and 18.4 MB at 720p: about four
  full-screen 32-bit buffers either way (Impeller on Vulkan). Going to 720p saves 21 MB of PSS on Home;
  everything else barely moves. The 1–2 GB phones the budget is for mostly have 720p-class screens.
- **The profile build isn't what users run.** On Home at 1080p, the just-installed profile build read
  178.6 MiB (182,873 kB), the same build after compile 150.7–151.3 MiB, and the compiled release build
  109.0–127.2 MiB. Code is 44.3 MiB in the first and 20–30 MiB in the last.
- **Biggest items we control, and cheap reductions** (named only; none made):
  1. **Graphics, 18–39 MB on Home**: the Impeller backend. Flutter 3.50.1 reads
     `io.flutter.embedding.android.ImpellerBackend` from the manifest, allowed in release
     (`FlutterEngineFlags.java`), so `opengles` instead of Vulkan is a one-line test. Its memory and
     frame times are unmeasured; Vulkan is Flutter's default for a reason, so it's worth trying only
     with a benchmark (the 32-bit run used OpenGLES and looked normal).
  2. **Code, 20–30 MiB on Home**: `libflutter.so` (11.3 MB) and `libapp.so` (7.7 MB) are mapped from the APK.
     Building with `--split-debug-info` (plus `--obfuscate`) makes `libapp.so` smaller and is needed
     anyway to symbolicate Sentry reports; the memory effect is unmeasured.
  3. **Dart heap and engine memory ("Unknown", 11 MB on Home, about 40 MB at the scenario peak)**:
     the peak is in the dev-only gallery at 2× text, which no user sees; real screens will be
     measured as they arrive.
  4. **Image cache**: limit 24 MB (12 MB on a low-RAM or ≤ 2 GB phone). It holds nothing today (no
     images until Phase 4), so lowering it saves nothing now; it matters for receipts.
  5. **Sentry**: `SentryNdkPreloadProvider` loads the native library at process start even without a
     DSN (merged manifest). `libsentry.so` is 0.9 MB, so removing it saves little and costs early
     native crash capture. Not worth it.
  6. **Fonts**: Inter 0.9 MB, Nastaliq 0.7 MB and Naskh 0.3 MB uncompressed; `.ttf mmap` PSS was
     1.2 MB in the profile build. Small.
  7. **The database isolate**: SQLite's page cache is capped at 2 MB per connection (PLAN §3.4); the
     isolate's own memory can't be separated in `dumpsys meminfo`. Expected small; not measured on its
     own.

## Decision (proposed)
1. **Home budget**: total PSS on Home after a cold start **≤ 110 MB**, measured on the **release build
   after `cmd package compile -m speed-profile`**, at **720 × 1600**: one cold start discarded, then the
   median of three. PLAN's number stays; the method changes. Today: 87.3 MB, so 22.7 MB of headroom for
   the real home screen (Phases 2–5). The 1080p figure is recorded each time for information, not
   judged.
2. **Scenario alarm** (regression alarm, not a user-facing budget): the profile memory scenario at 720 ×
   1600, peak total PSS **≤ 210 MB** and peak RSS inside the app **≤ 265 MB** (today 188.9 MB and 241 MB,
   plus about 10%). These replace PLAN's 150 MB PSS and 220 MB RSS. When a phase grows the scenario, the
   new baseline and alarm are proposed to the owner at that phase's review; a rise without a new scenario
   step is a regression to explain.
3. **Unchanged**: Dart heap ≤ 40 MB (still read by hand in DevTools, still unmeasured), the image cache
   limits, the SQLite settings.
4. **The real check stays before release** (ADR-0026 amendment): the release build on a 1–2 GB phone with
   a 720p-class screen, where Android's memory pressure is real.

## Consequences
- `memory_check.ps1` changes after approval: build and install the release APK, compile it, measure Home
  as above, then run the profile scenario; set 720 × 1600 and 293 dpi first and reset them on every exit
  path, and stop if the size didn't apply. On MIUI that needs "USB debugging (Security settings)".
- The 720p results are a simulation on a fast phone: the same pixels as a low-end screen, but not its
  GPU driver or memory pressure.
- Numbers from this phone are optimistic; they set the trend between phases, not the verdict.
