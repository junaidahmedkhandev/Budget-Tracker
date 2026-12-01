# 0015. Urdu typeface: Noto Nastaliq Urdu, with Naskh as the dense-screen fallback

Status: Accepted (owner, 2026-12-02); benchmark pending in Phase 1 · Changes: SPEC §2.7, F34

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
