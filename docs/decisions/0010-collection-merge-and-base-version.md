# 0010. Merge rules for collections, and what `baseVersion` is for

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §9 (merge rules)

## Context
SPEC §9 defines a three-way merge per field, using `{field: {base, new}}`, and also sends a
`baseVersion` with each change. It doesn't say how collections inside an aggregate merge: tags on a
transaction, budget categories, budget amounts, attachment metadata, and split shares (v1.1). It also
doesn't say what `baseVersion` is for when every field already carries its own `base`.

## Decision
- **Sets** (`tagIds`, `categoryIds`) merge as `add` and `remove` operations. They never conflict; only
  the final set is validated.
- **Keyed maps** (budget `amounts` by `effectiveFrom`, attachments by ID, the maps in user settings and
  notification preferences) merge **per key**, three-way, with `null` meaning the key is absent.
  Attachment values are immutable; they can only be added or removed.
- **Unit fields** (`splitShares` [v1.1], `alertThresholds`, `byWeekdays`) are replaced whole, through
  the normal three-way rule.
- **`baseVersion`** is a fast path and a diagnostic. It decides whether a fully applied change reports
  `applied` (the version matched) or `merged` (the version was behind, but no field conflicted).
  **Correctness never depends on it**; conflicts come only from the per-field `base` values.
- **The merged aggregate must pass validation.** If it doesn't, the incoming change is rejected as a
  whole.

## Consequences
- Adding and removing tags concurrently never surprises anyone. Budget amounts conflict only when two
  devices change the same period.
- Split-share edits (v1.1) conflict as a unit, which matches how people think about a split.
- The rules are in `contracts/sync-protocol.md` §7, with vectors in `sync/merge` and `sync/collections`.
