# 0017. SPEC §18 defaults confirmed in Phase 0

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §18 (decision column)

## Context
Phase 0 reviewed every §18 decision. The decisions that changed have their own ADRs (D1 → 0002,
D7 → 0003, D8 → 0004, D12 → 0005, D13 → 0006, D16 → 0007, D17 → 0008, D20 → 0016). This ADR records
the defaults that were confirmed, and the details pinned down while confirming them.

## Decision

| # | Confirmed as |
|---|---|
| D2 | PDF export [v1.1] is tried in this order: Dart `pdf` → on-device HTML-to-PDF with `printing` → server-side only with a permissively licensed library approved first (QuestPDF excluded, ADR-0014). Prototype Urdu first |
| D3 | Frankfurter v2 with a configurable fallback provider. PKR coverage and the v2 API are verified at v1.1.2 |
| D4 | FCM silent "tickles" plus pull, at most one per book per 30 s. No websockets |
| D5 | A small custom recurrence model (PLAN §6.6) with shared test vectors. No RRULE |
| D6 | DTOs generated from `contracts/openapi.json` by `swagger_parser` 2.4.0 (models only). The API and sync clients are hand-written on Dio |
| D9 | RevenueCat, decided at v1.1.10 after a pricing check |
| D10 | Claude API: `claude-haiku-5-5` for parsing (structured outputs), `claude-sonnet-5-5` for chat with read-only tools. No-training terms, pricing and the final choice are confirmed at v1.1.6 |
| D11 | On-device ML Kit text recognition first (Play Services model on Android to keep the app small), with AI as the fallback. iOS minimum version is re-checked when ML Kit is adopted |
| D14 | No certificate pinning in v1; revisited in Phase 7 |
| D15 | Android minSdk 24, targetSdk and compileSdk 36 (Flutter 3.50 supports API 24–37; Play has required target 36 since 31 Aug 2026). iOS 15.0 when iOS ships (Flutter's minimum). Re-checked whenever a plugin raises its own minimum. **Amended by ADR-0026**: minSdk 24 is kept on purpose to reach older phones, and is raised only with the owner's approval |
| D18 | No Apple sign-in on Android. In v1.1 it is iOS-only, and "add a password" covers moving to Android |
| D19 | Sharing is by whole books |

## Consequences
- SPEC §18's "Recommended default" column becomes "Decision (Phase 0)", with links to these ADRs.
