# 0009. Deterministic ID rules

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §9 (IDs), F3

## Context
SPEC §9 gives seeded categories, tags and keyword rules UUIDv5 IDs derived "from their normalized
text", gives recurring occurrences UUIDv5(rule ID, date), and gives deterministic IDs to budget-alert
log entries. Phase 0 found three gaps:
1. Without a book in the namespace, "groceries" in two books would collide.
2. Text can be renamed. If the tag "food" becomes "meals" and someone creates "food" again, the new tag
   derives the old tag's ID.
3. Merging guest data into an existing book needs the IDs remapped.

## Decision
- **Namespaces** (UUIDv5, RFC 9562):

  | Kind | Namespace | Name |
  |---|---|---|
  | Seeded category | bookId | `category:<systemKey>` |
  | Tag | bookId | `tag:<norm(name)>` |
  | Keyword rule | bookId | `keyword:<norm(keyword)>` |
  | Recurring occurrence | ruleId | `YYYY-MM-DD` (scheduled date) |
  | User settings | userId | `user-settings` |
  | Notification preferences | userId | `notification-preferences` |
  | Budget alert log | budgetId | `alert:<userId>:<periodStart>:<threshold>` |

  UUIDs inside names are lowercase hyphenated text.
- **`norm-v1`** (PLAN §6.12) is frozen, because IDs depend on it. Any change needs a new version and an
  ADR.
- **IDs are derived only at creation.** Renaming keeps the ID.
- **Creating with a derived ID that already exists:**
  - Live, with the same normalized text: reuse it.
  - Renamed or deleted, and the device knows: use a UUIDv7.
  - Renamed or deleted, and the device doesn't know: the server applies the generated-row merge (a
    renamed target merges, accepted as documented behavior; a deleted target is a delete-vs-edit
    conflict, offered as "Restore").
- **Tag names aren't unique-constrained**, the same as account and category names in SPEC §9.
  Duplicates created offline are merged by the user.
- **Guests** use a random local guest ID wherever a user ID is needed. On upgrade, every ID derived
  from it is recomputed and its references rewritten.
- **Merging guest data into an existing book** remaps:
  - categories by system key, or by (kind, parent, normalized name) for custom ones
  - tags and keyword rules by UUIDv5 in the target namespace
  - accounts by the user's choices

  UUIDv7 IDs and occurrence IDs stay the same.
- **C#** needs a hand-written UUIDv5 that writes RFC byte order, because `Guid`'s internal layout is
  mixed-endian. The shared `ids/` test vectors pin both implementations.

## Consequences
- The full rules are in `contracts/sync-protocol.md` §4 and §8.9, with scenarios S12, S15, S16 and S17.
- The rename-then-recreate case (S17) shows the renamed tag. That's accepted as rare and harmless.
