# 0015. Urdu typeface: Noto Nastaliq Urdu, with Naskh as the dense-screen fallback

Status: Accepted (owner, 2026-12-02); Phase 1 benchmark done (2026-12-05): Nastaliq everywhere · Changes: SPEC §2.7, F34

## Context
Pakistani readers expect Nastaliq. It needs much taller line heights, and complex shaping can be slow
on low-end phones, especially in long lists with long Urdu category names.

## Decision
- **Urdu UI text** uses **Noto Nastaliq Urdu** (OFL-1.1, bundled), with the Urdu type scale in PLAN §12.2
  (about 1.9× line height).
- **Amounts and Western digits** always use the Latin font of the chosen direction, with tabular figures.
- **Phase 1 benchmark** on the reference phone (2–4 GB RAM), in profile mode:
  - a 200-row transaction list
  - the category grid
  - a report table

  All three use the longest Urdu names and notes.
- **If the 90th-percentile frame time is over 16 ms** (or the jank is visible), lists, tables and the
  category grid switch to **Noto Naskh Arabic** (OFL-1.1, bundled). Headings and the rest of the UI stay
  Nastaliq.

## Consequences
- Both fonts are bundled, and the size impact is measured against the 30 MB download limit.
- Phase 1 appends the benchmark results and the final choice to this ADR.

## Phase 1 benchmark results (stop point 2, 2026-12-05)
Run with `mobile/integration_test/urdu_font_benchmark_test.dart` (`flutter drive --profile --no-dds`) on
the owner's development phone, not the 2–4 GB reference device this ADR assumes: Redmi Note 11,
Snapdragon 680, Android 13, 6 GB RAM, so the results are optimistic (PROGRESS "Development phone and
reference device"), Impeller on Vulkan, display at 60 Hz. Each screen: three
1.5 s drags, then five fast flings to the end and back. The stand-in screens use the design-system
components (TransactionRow, CategoryTile in rows of three, a 200-row table of category, count and
amount) with the longest seeded Urdu names and long Urdu notes. Naskh keeps Nastaliq's sizes and line
heights, so only the font differs. A warm-up pass in English isn't counted.

Frame times in ms (build / raster), over about 1,250–1,650 frames per screen:

| Screen | Font | p90 | p99 | Worst | Frames over 16 ms (build / raster) |
|---|---|---|---|---|---|
| 200-row list | Nastaliq | 3.5 / 6.7 | 5.9 / 9.5 | 29.8 / 21.1 | 1 / 3 |
| 200-row list | Naskh | 5.3 / 6.7 | 8.1 / 8.8 | 13.0 / 13.4 | 0 / 0 |
| Category grid | Nastaliq | 1.0 / 7.2 | 4.1 / 10.5 | 26.0 / 13.8 | 1 / 0 |
| Category grid | Naskh | 1.4 / 7.1 | 6.9 / 10.1 | 12.7 / 13.3 | 0 / 0 |
| Report table | Nastaliq | 3.9 / 7.1 | 7.9 / 9.1 | 21.2 / 13.7 | 1 / 0 |
| Report table | Naskh | 3.4 / 6.8 | 6.2 / 9.9 | 12.1 / 14.0 | 0 / 0 |

**Result: Nastaliq stays everywhere, dense screens included.** Its 90th percentile is at most 3.9 ms
build and 7.2 ms raster, far under the 16 ms rule, and also under 11.1 ms for this phone's 90 Hz mode.
Nastaliq's only cost shows in the worst frame: one slow build frame per screen (21–30 ms), very likely
the first shaping of new Nastaliq text, where Naskh's worst is 13 ms. That's 1–4 frames in about 1,500
and wasn't visible as jank.

**Size**: compressed in the APK, Noto Nastaliq Urdu is 353 KB and Noto Naskh Arabic 155 KB (Inter
448 KB, Lucide 7 KB after tree shaking). Naskh stays bundled as the fallback named above.

**Re-check before release**: this phone is faster than the 1–2 GB phones the app is designed for
(ADR-0026). The benchmark runs again on the low-end phone or emulator used for the before-release
checks (ADR-0026 amendment); if the 16 ms rule fails there, dense screens switch to Naskh as decided.
