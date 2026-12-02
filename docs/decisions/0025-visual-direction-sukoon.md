# 0025. Visual direction: A, Sukoon

Status: Accepted (owner, 2026-12-02, Phase 0 approval) · Changes: PLAN §12, §19 Phase 1 · Fulfils: SPEC §2.7

## Context
SPEC §2.7 asks for a calm, trustworthy look, a designed dark theme, and Urdu that reads well. The owner
gave no brand inputs (ADR-0016), so PLAN §12 proposed three directions, each with measured contrast:
- **A. Sukoon**: teal on warm paper.
- **B. Siyahi**: ink and saffron.
- **C. Bahaar**: indigo and coral.

The owner compared them as real Home and Add transaction screens, in light and dark, English and Urdu,
in `docs/design/visual-directions.html`.

## Decision
**Direction A, Sukoon**, is the app's visual direction. Phase 1 builds the design system from A's
tokens in PLAN §12, and only those:
- **Colors**: the "A light" and "A dark" columns of PLAN §12.1. Every text pair is at least 4.5:1,
  and outlines are at least 3:1, measured against `surface`.
- **Type**:
  - Inter for Latin text and every amount (tabular figures, amounts semibold 600; `amountDisplay`
    36/44).
  - Noto Nastaliq Urdu for Urdu, with the Naskh fallback for dense screens decided by the Phase 1
    benchmark (ADR-0015).
  - Type scale as in PLAN §12.2.
- **Shape**: radius 12 for cards and 16 for sheets, on the §12.3 scale.
- **Depth**: soft shadows in light mode, tonal surface steps in dark mode.
- **Icons**: Lucide, as for every direction.

## Consequences
- PLAN §12 marks A as decided. The B and C tokens stay in the plan as a record, but aren't built.
- Phase 1's contrast test re-checks A's pairs. The component gallery and goldens use A in
  light/dark × LTR/RTL.
- The app icon, store screenshots and feature graphic (Phase 7) follow A.
- `docs/design/visual-directions.html` stays as the record of the comparison. The Phase 1 component
  gallery becomes the reference for how things look.
