# Fonts

Bundled, never downloaded at runtime (PLAN §4.3). All are under the SIL Open Font License 1.1; each
license file sits next to its font, and the app shows them on its licenses page.

Source: the `google/fonts` repository at commit `659809eda7ec80537c26fcc286990c183a71dab0`
(downloaded 2026-12-03). They are variable fonts: text styles set the `wght` axis
(`FontVariation.weight`), so one file covers every weight the type scale uses (PLAN §12.2).

| File | From | Use | SHA-256 |
|---|---|---|---|
| `Inter-Variable.ttf` | `ofl/inter/Inter[opsz,wght].ttf` | Latin text and every amount (tabular figures), direction A (ADR-0025) | `29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031` |
| `NotoNastaliqUrdu-Variable.ttf` | `ofl/notonastaliqurdu/NotoNastaliqUrdu[wght].ttf` | Urdu text (ADR-0015) | `98a4787f34eb6fde57fb9a1121a8f216301196ab0da98ea110cad581be8abbcd` |
| `NotoNaskhArabic-Variable.ttf` | `ofl/notonaskharabic/NotoNaskhArabic[wght].ttf` | Urdu on dense screens if the Nastaliq benchmark says so (ADR-0015) | `67b5a525a661b607971fbd3f96a81b89d3a768e74534fca84f18ac97e6fab72f` |

To update: download the files from a newer commit, record the commit and hashes here, and rerun the
goldens.
