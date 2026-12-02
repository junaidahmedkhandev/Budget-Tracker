# Sync protocol, version 1

Status: **accepted** (owner, 2026-12-02, Phase 0) · Implemented in Phase 3 · Source requirements: SPEC §8.6–§8.9 and §9 ·
Decisions: ADR-0009 (deterministic IDs), ADR-0010 (collection merges and `baseVersion`), ADR-0011
(access revocation), ADR-0012 (refresh grace).

This document is the contract between the server (`backend/…/Sync`) and the device sync engine
(`mobile/lib/core/sync`). Any change to it needs an ADR, plus a protocol version bump if it isn't
backward compatible.

## 1. Concepts

- **Scope**: an ordered change stream. Each book is one scope (`type: book`, `id` = book ID), and each
  user is one scope (`type: user`, `id` = user ID) for user-scoped data.
- **Aggregate**: the unit that is versioned and synced (§3). Children (tags on a transaction,
  attachment metadata, budget amounts) travel inside their root and have no version of their own.
- **`version`**: an integer per aggregate. It goes up by 1 each time the server applies a change to it.
- **`seq`** (`change_seq`): an integer per scope that the server assigns each time it commits a change
  to an aggregate. It's unique and strictly increasing within the scope, and **sequence order equals
  commit order**.
- **Tombstone**: an aggregate whose `deletedAt` is set. It's still returned by pulls, and kept for at
  least 180 days.
- **Cursor**: the highest `seq` the device has applied for a scope.
- **`purgedThroughSeq`**: the highest `seq` of any tombstone the server has purged in the scope. A
  cursor below it can no longer be continued.

## 2. Transport

- HTTPS only, JSON, camelCase.
- Requests carry `Authorization: Bearer <access>`, `X-Device-Id`, `X-App-Version`, `X-Platform`, and
  **`X-Sync-Protocol: 1`**.
- Responses are gzip-compressed (`Accept-Encoding: gzip`). Push bodies are sent with
  `Content-Encoding: gzip`.
- **Limits.**
  - Push: ≤ **500** changes and ≤ **2 MB** after decompression (`413 sync_batch_too_large`).
  - Pull: `limit` defaults to 500, maximum 1,000.
- **Protocol versions.** The server accepts the current and the previous protocol version. Anything
  else returns `426 sync_protocol_unsupported`, and the app shows the forced-update screen.

| Endpoint | Purpose |
|---|---|
| `GET /v1/books` | Books the caller belongs to, with role and status. The authority for access (ADR-0011) |
| `PUT /v1/books/{bookId}` | Idempotent book creation. Required before the first push to a new book |
| `GET /v1/books/{bookId}/changes?after={seq}&limit={n}` | Pull a book scope |
| `POST /v1/books/{bookId}/changes` | Push to a book scope (`Idempotency-Key` required) |
| `GET /v1/me/changes?after=&limit=` · `POST /v1/me/changes` | Pull and push for the user scope |

## 3. Entities and field kinds (v1)

Wire names are camelCase. The field lists are in PLAN §7; this table classifies the fields that aren't
plain scalars.

| Entity (`entity`) | Scope | Sets (add/remove) | Keyed maps (per key) | Unit fields (replaced whole) | Server-managed (read-only) | Immutable after create |
|---|---|---|---|---|---|---|
| `book` | book | — | — | — | `ownerUserId`, `deletionRequestedAt`, `purgeAfter` | `type`; `currencyCode` once a transaction exists |
| `bookMember` | book | — | — | — | **whole entity** (devices never push it) | — |
| `account` | book | — | — | — | — | `currencyCode` (always the book's currency in v1) |
| `category` | book | — | — | — | — | `kind`, `systemKey`, `isProtected` |
| `tag` | book | — | — | — | `normalizedName` (derived) | — |
| `keywordRule` | book | — | — | — | `normalizedKeyword` (derived) | `keyword` |
| `template` | book | `tagIds` | — | — | — | — |
| `recurringRule` | book | `tagIds` | — | `byWeekdays` | — | — |
| `budget` | book | `categoryIds` | `amounts` (key = `effectiveFrom`) | `alertThresholds` | — | — |
| `transaction` | book | `tagIds` | `attachments` (key = attachment ID; value immutable, add/remove only) | `splitShares` [v1.1] | `normalizedPayee` (derived); each attachment's `uploadStatus`, `uploadedAt`, `rejectedReason` | — |
| `userSettings` | user | — | `decimalsByCurrency`, `defaultAccountByBook` | — | — | — |
| `notificationPreferences` | user | — | `types` | — | — | — |
| `consentRecord` | user | — | — | — | — | **all** (append-only: `create` only) |
| `budgetAlertLog` | user | — | — | — | — | **all** (`create` only; a duplicate create is a no-op) |

The server manages these on every entity: `version`, `seq`, `createdBy`, `updatedBy`, `updatedAt`,
`deletedBy`. `createdAt` is set by the client, and the server clamps it to at most its own time + 5 min.

Money values are `{ "amountMinor": <int>, "currency": "<ISO>" }` and compare as a whole. Dates are
`YYYY-MM-DD`, instants are ISO 8601 UTC, and rates are decimal strings.

## 4. IDs (ADR-0009)

- New aggregates use client-generated **UUIDv7**.
- Deterministic **UUIDv5** (RFC 9562), as `name` within `namespace`:

| Kind | Namespace | Name |
|---|---|---|
| Seeded category | bookId | `category:<systemKey>` |
| Tag | bookId | `tag:<norm(name)>` |
| Keyword rule | bookId | `keyword:<norm(keyword)>` |
| Recurring occurrence | ruleId | `YYYY-MM-DD` (scheduled date) |
| User settings | userId | `user-settings` |
| Notification preferences | userId | `notification-preferences` |
| Budget alert log | budgetId | `alert:<userId>:<periodStart>:<threshold>` |

- `norm` is **norm-v1** (PLAN §6.12) and is frozen. UUIDs inside names are lowercase and hyphenated.
- **Derived only at creation.** Renaming keeps the ID.
- **Creating a tag or keyword whose derived ID already exists:**
  - Live, with the same normalized text: reuse the existing row (no change).
  - Renamed or deleted, and the device *knows it*: the new row gets a UUIDv7 instead.
  - Renamed or deleted, and the device *doesn't know*: the push is a `create` of an existing ID, and
    the generated-row rule in §7.4 applies. A renamed target merges; a deleted target is a
    delete-vs-edit conflict, offered as "Restore".
- **Guests** use a random local guest ID wherever a user ID is needed. When the guest upgrades, every
  ID derived from it is recomputed with the real user ID (§8.9).
- **Merging guest data into an existing book** recomputes book-scoped UUIDv5 IDs in the target book's
  namespace and remaps all references (§8.9). UUIDv7 IDs stay as they are.

## 5. Pull

```http
GET /v1/books/0193a6e1-77c2-7d3e-8f00-3c1d2b4a5e6f/changes?after=1040&limit=500
X-Sync-Protocol: 1
```

```json
{
  "scope": { "type": "book", "id": "0193a6e1-77c2-7d3e-8f00-3c1d2b4a5e6f" },
  "changes": [
    { "seq": 1041, "entity": "category", "id": "5f6e…", "version": 4,
      "data": { "kind": "expense", "parentId": null, "systemKey": "expense.food.chai", "name": null,
                "icon": "coffee", "color": "#8A5A00", "sortOrder": 3, "hidden": false, "archivedAt": null,
                "isProtected": false, "mergedIntoId": null, "createdAt": "…", "createdBy": "…",
                "updatedAt": "…", "updatedBy": "…", "deletedAt": null, "deletedBy": null,
                "source": "system", "deviceId": null } },
    { "seq": 1042, "entity": "transaction", "id": "0193a6ef-…", "version": 7,
      "data": { "kind": "expense", "status": "posted", "accountId": "…", "toAccountId": null,
                "amount": { "amountMinor": 125000, "currency": "PKR" }, "rateToBook": "1",
                "categoryId": "5f6e…", "localDate": "2026-12-02", "localTime": "10:15:00",
                "utcOffsetMinutes": 300, "note": "chai with Ali", "payee": null,
                "tagIds": ["…"], "attachments": { "0193…": { "contentType": "image/jpeg", "sizeBytes": 183000,
                "sha256": "…", "width": 1536, "height": 2048, "uploadStatus": "available" } },
                "deletedAt": null, "…": "…" } }
  ],
  "nextSeq": 1042,
  "hasMore": false
}
```

- Changes are ordered by `seq`. Each carries the **whole current aggregate**, tombstones included
  (`deletedAt` set). Fields the device doesn't know must be ignored, never treated as an error.
- `nextSeq` is the `seq` of the last change returned, or `after` if none were returned. The device
  stores it as its new cursor, **in the same local transaction that applies the page**.
- If `after < purgedThroughSeq`, the server returns **`410 sync_cursor_expired`** (§8.7).
- Non-members get `404 book_not_found`. Removed members get **`403 book_access_revoked`** (§8.8).

## 6. Push

```http
POST /v1/books/0193a6e1-…/changes
Content-Encoding: gzip
Idempotency-Key: 0193a6f0-0000-7000-8000-000000000001
X-Sync-Protocol: 1
```

```json
{
  "changes": [
    { "changeId": "0193a6f0-1c2d-7aa1-9b1e-5f0c3d2e1a01", "entity": "transaction", "id": "0193a6ef-…",
      "op": "create",
      "data": { "kind": "expense", "accountId": "…", "amount": { "amountMinor": 125000, "currency": "PKR" },
                "categoryId": "5f6e…", "localDate": "2026-12-02", "utcOffsetMinutes": 300,
                "tagIds": [], "attachments": {}, "createdAt": "2026-12-02T05:15:30Z", "source": "manual" } },

    { "changeId": "…", "entity": "transaction", "id": "0193a5aa-…", "op": "update", "baseVersion": 6,
      "fields": {
        "note":   { "base": "chai", "new": "chai with Ali" },
        "amount": { "base": { "amountMinor": 8000, "currency": "PKR" }, "new": { "amountMinor": 9000, "currency": "PKR" } } },
      "sets": { "tagIds": { "add": ["…"], "remove": [] } },
      "maps": { "attachments": { "0193b0…": { "base": null, "new": { "contentType": "image/jpeg", "sizeBytes": 183000,
                "sha256": "…", "width": 1536, "height": 2048 } } } } },

    { "changeId": "…", "entity": "budget", "id": "…", "op": "update", "baseVersion": 2,
      "maps": { "amounts": { "2026-12-01": { "base": null, "new": 6000000 } } } },

    { "changeId": "…", "entity": "category", "id": "…", "op": "delete", "baseVersion": 3 },

    { "changeId": "…", "entity": "transaction", "id": "…", "op": "restore", "baseVersion": 9,
      "fields": { "note": { "base": "chai", "new": "chai with Ali" } } },

    { "changeId": "…", "entity": "transaction", "id": "<UUIDv5(ruleId, 2026-12-01)>", "op": "create",
      "generatedBase": { "kind": "expense", "status": "pending", "amount": { "amountMinor": 349900, "currency": "PKR" }, "…": "…" },
      "data":          { "kind": "expense", "status": "posted",  "amount": { "amountMinor": 349900, "currency": "PKR" }, "…": "…" } }
  ]
}
```

**Operations:**

| `op` | Meaning | Required |
|---|---|---|
| `create` | A new aggregate, with full `data` (sets as arrays, maps as objects). Generated rows also send `generatedBase` (§7.4) | `data` |
| `update` | Only what changed: `fields` (scalars and unit fields as `{base, new}`), `sets` (`{add, remove}`), `maps` (`{key: {base, new}}`, where `null` means the key is absent) | `baseVersion` and at least one change |
| `delete` | Soft delete (tombstone) | `baseVersion` |
| `restore` | Clears the tombstone, optionally re-applying edits from the inbox | `baseVersion` |

**Response** (`200`, even when individual changes conflict or are rejected):

```json
{
  "results": [
    { "changeId": "…01", "status": "applied",  "version": 1, "seq": 1043 },
    { "changeId": "…02", "status": "merged",   "version": 8, "seq": 1044 },
    { "changeId": "…03", "status": "conflict", "version": 9, "seq": 1045,
      "conflicts": [ { "field": "note", "server": "chai", "mine": "chai with Ali" } ] },
    { "changeId": "…04", "status": "conflict", "reason": "deleted", "version": 4, "seq": null,
      "deletedAt": "2026-12-01T09:00:00Z" },
    { "changeId": "…05", "status": "rejected", "code": "validation_category_kind_mismatch", "field": "categoryId" }
  ],
  "lastSeq": 1045
}
```

**Statuses:**

| Status | Meaning |
|---|---|
| `applied` | Everything applied, and `baseVersion` matched (or a new ID was created) |
| `merged` | Everything applied, but `baseVersion` was behind. Each changed field's `base` matched the server, so nothing conflicted |
| `conflict` | One or more fields conflicted. The server kept its values for those fields and applied the rest; if anything was applied, `version` and `seq` are new. With `reason: "deleted"`, the target is a tombstone and nothing was applied (delete beats edit) |
| `rejected` | Nothing applied. `code` comes from PLAN §6.11 or §11 here. Also used for authorization failures inside the scope, such as `field_not_writable` |

**Idempotency, at two levels:**
1. **Batch.** The `Idempotency-Key` is stored per user with a hash of the request body for 7 days.
   - Same key, same hash: the stored response is returned, with no side effects.
   - Same key, different hash: `422 idempotency_key_reused`.
2. **Change.** `changeId` is stored with its result for 30 days. A change that's already applied returns
   its stored result with `"duplicate": true`. This holds even if the device later re-batches it
   differently.

**Processing order on the server:**
1. Authenticate, check the protocol version, check the role (viewers get `403 book_read_only`;
   removed members get `403 book_access_revoked`).
2. Open one database transaction and lock the scope (`SELECT … FROM sync.scopes … FOR UPDATE`, held
   until commit).
3. Order the changes by dependency:
   `book` → `account` → `category` (parents before children) → `tag` → `keywordRule` → `template` →
   `recurringRule` → `budget` → `transaction` (occurrences after their rule).
   Within one entity, the batch order is kept.
4. For each change: run the idempotency check → merge (§7) → validate the *merged* aggregate →
   assign `version` and `seq` through `SyncWriter`. A change whose reference points at an entity
   rejected in this batch is rejected with `dependency_rejected`.
5. Commit. An unexpected error rolls back the whole batch (`500`), and the device retries with the same
   key.

## 7. Merge rules

### 7.1 Scalars and unit fields (three-way, per field)

For a field with client `base` and `new`, and current server value `server`:

| Case | Result |
|---|---|
| `server == base` | Apply `new` |
| `server == new` | Nothing to do; counts as applied (both sides made the same change) |
| otherwise | **Conflict**: the server value stays, and `{field, server, mine: new}` is reported |

Equality is structural on the canonical JSON value (Money compares amount and currency; dates compare
as strings).

### 7.2 Sets (`add` / `remove`)

- `add` inserts each element that's missing. `remove` deletes each element that's present.
- Sets never conflict. The final set is validated (for example, ≤ 10 tags, and every element must exist
  in the book).

### 7.3 Keyed maps

Each key is a separate three-way field with `null` meaning absent:
- `base null → new X` adds the key.
- `base X → new null` removes it.
- `base X → new Y` changes it.

Conflicts are reported per key as `field: "<map>.<key>"`. Attachment values are immutable: a change to
an existing attachment key other than removing it is rejected with `field_not_writable`.

### 7.4 Create, generated rows, restore

- A **`create` for an ID that doesn't exist** inserts `data`.
- A **`create` with `generatedBase` for an ID that exists** (two devices generated the same occurrence,
  seeded category or tag): every field where `data` differs from `generatedBase` is merged as
  `{base: generatedBase.field, new: data.field}`. The status is `merged` or `conflict`. It never fails
  because the ID exists.
- A **`create` without `generatedBase` for an ID that exists**:
  - The same `changeId` was seen before: duplicate (§6).
  - Otherwise: `rejected` with `change_id_reused`. This can't happen with UUIDv7, and it's reported to
    Sentry.
- **`create` or `update` on a tombstone**: `conflict` with `reason: deleted`. The device's values go to
  the inbox with a **Restore** option, which sends `restore` plus the edits.
- **`delete` on an already-deleted aggregate**: `applied`, with no new version.
- **`delete` after a concurrent edit**: applied. Delete beats edit, and the edit is not reported.

### 7.5 Validation of the merged result

The merged aggregate must pass every validation rule (PLAN §6.11). For example, two devices could
change a transfer's `accountId` and `toAccountId` to the same account. If the merged aggregate fails,
**the incoming change is rejected as a whole**, and nothing from it is applied.

### 7.6 Merge redirects (categories and tags)

Merging category A into B rewrites every reference on the merging device and sets
`A.mergedIntoId = B` and `A.deletedAt`. Any later change that references a merged row (from a device
that was offline) is **rewritten to the target** by the server before it's validated. Pulls deliver
the rewritten values. Devices apply the same redirect to their local data when a merged row arrives.

### 7.7 Unknown and server-managed fields

- An unknown entity is rejected with `entity_unknown`. An unknown field is rejected with
  `field_not_writable`. The server is always deployed before the apps that need its new fields.
- Writing a server-managed or immutable field is rejected with `field_not_writable`.
- Only changed fields are pushed, so an older app version never erases fields it doesn't know about.

## 8. Device engine

### 8.1 Local writes and the queue

Every user action is **one Drift transaction**: it updates the rows and FTS and upserts a `sync_queue`
entry. **Coalescing** applies to entries that aren't in an in-flight batch yet:

| Existing entry | New action | Result |
|---|---|---|
| create | update | The create's `data` is updated |
| create | delete | Both entries are dropped (the server never saw the row) |
| update | update | Fields merge: the first `base` and the last `new` are kept; fields whose `new == base` are dropped; set ops are combined; map keys merge three-way |
| update | delete | Becomes a delete with the update's `baseVersion` |
| delete | restore | Both are dropped |

An entry that ends up with nothing to change is deleted. Entries already in an in-flight batch are
never modified; later actions create new entries.

**Guests write to the queue too.** It's uploaded when they upgrade (§8.9).

### 8.2 Sync cycle

```mermaid
sequenceDiagram
  participant E as Device engine
  participant L as Local DB
  participant S as Server
  E->>L: acquire sync_lease (2 min, renewed)
  E->>S: GET /v1/books (discover new or removed books)
  loop each scope (user, then each book)
    loop while queue has entries
      E->>L: open batch (≤ 500 oldest entries, new Idempotency-Key, persisted)
      E->>S: POST …/changes (gzip, Idempotency-Key)
      S-->>E: 200 results
      E->>L: apply results (versions, inbox items, drop entries) in one transaction
    end
    loop until hasMore = false
      E->>S: GET …/changes?after=cursor
      S-->>E: page
      E->>L: apply page + rebase pending + advance cursor (one transaction)
    end
  end
  E->>L: release lease, then re-evaluate budget alerts and reschedule notifications
```

- **Triggers**: app open, return to the foreground, 3 s after a local write, after each push, hourly
  (WorkManager, network required), and "Sync now".
- **Retries.** Network errors and `5xx` retry the **same batch with the same key**, backing off
  exponentially with jitter (1 s → 1 h). The batch stays the same until it gets a definite answer.
- **Tokens.** On `401 auth_token_expired`, refresh once (single-flight) and retry.

### 8.3 Applying push results

| Result | Device action |
|---|---|
| `applied` / `merged` | Set the local `server_version` to `version` and drop the entry |
| `conflict` (fields) | Add a `field_conflict` inbox item per field (`mine`, `theirs`) and drop the entry. The next pull overwrites the row with the server's values |
| `conflict` (`deleted`) | Add a `deleted` inbox item with the attempted values; the tombstone arrives by pull |
| `rejected` on an update or delete | Add a `rejected` inbox item with the code and the values; the pull restores the server state |
| `rejected` on a create | Remove the local row (the server never had it) and keep its full data in the inbox item ("Couldn't save · Edit · Discard") |
| `duplicate: true` | Same as the original status |

### 8.4 Applying pulls (rebase)

For each incoming aggregate:
- If **no queue entries** exist for it, upsert it as received.
- Otherwise, write the server data, then **re-apply the pending entries on top**: the `new` value of
  each pending field, pending set ops, and pending map keys. The entries' `base` values are left as
  they are, which is what allows conflict detection on the next push.
- Tombstones set `deleted_at`. FTS is updated in the same transaction.
- The device's own changes come back as echoes with versions it already has. That's harmless.

### 8.5 Sync issues inbox

| Kind | Shows | Actions |
|---|---|---|
| `field_conflict` | Field, this phone's value, the other device's value | **Keep mine** (queues `{base: theirs, new: mine}`) · **Keep theirs** (dismiss) |
| `deleted` | "Deleted on another device" with the attempted edit | **Restore with my edit** (`restore` + fields) · **Discard** |
| `rejected` | The localized error for `code`, with the values | **Edit** (opens the editor pre-filled) · **Discard** |
| `purged` | "This item no longer exists on the server" (after a full resync) | **Recreate** (as a new item, new ID) · **Discard** |
| `revoked_book` | "You no longer have access to <book>" (informational) | **OK** |

### 8.6 Concurrency on the device

- The `sync_lease` row keeps the foreground engine and the WorkManager isolate from syncing at the same time.
- Local writes never wait for sync.
- A pull page and the user's edits are separate SQLite transactions. The rebase in §8.4 makes their
  order irrelevant.

### 8.7 Cursor expiry and full resync

On `410 sync_cursor_expired`:
1. Push all pending entries; pushes don't depend on the cursor.
2. Set `full_resync_required` and pull from `after=0`. Apply each page normally, recording every ID
   seen in a temporary table.
3. Afterwards, delete the scope's local aggregates that weren't seen and have no pending entries. Those
   that weren't seen but *have* pending entries become `purged` inbox items and are removed locally.
4. Clear the flag.

### 8.8 Access revocation (ADR-0011)

On `403 book_access_revoked` from a pull or push on book B:
1. Call `GET /v1/books`.
2. **If B is absent**: delete B's local aggregates, its queue entries (unsynced changes are discarded,
   as SPEC §9 says), its inbox items and its cursor. Add a `revoked_book` notice and switch to another book.
3. **If B is still listed**: treat it as transient. Back off, retry later, and report to Sentry.
   **Nothing is deleted.**

No other status code ever deletes local data. `401 auth_account_deactivated` signs the device out and
removes the account's data, with a notice (F37).

### 8.9 Guest upgrade (F3)

- **New account.**
  1. Recompute user-derived IDs from the guest ID to the real user ID (user settings, notification
     preferences, alert logs), rewriting the rows and queue entries.
  2. `PUT /v1/books/{id}` for every local book.
  3. Push the queue as usual. All IDs are kept.
- **Existing account that has data.** The user picks one:
  - **Separate book**: the same as a new account, for the guest books.
  - **Merge into book T**:
    1. Fully pull T.
    2. Build the mapping:
       - categories: system key → T's ID; custom categories by (kind, parent, normalized name)
       - tags and keyword rules: UUIDv5 in T's namespace
       - accounts: as the user mapped them, or "add as new"
    3. Re-home every guest row into T: change `bookId`, remap references, recompute UUIDv5 IDs.
       Rows that map onto existing T rows are dropped. UUIDv7 rows and recurring occurrence IDs are kept.
    4. Delete the guest book locally, and enqueue creates for the re-homed rows.
    5. Push.
  - **Discard**: offer a backup file, then delete the guest data.
- **User-scoped data.** The account's existing settings win over the guest's. Guest consent records
  are appended, because they're valid history. Alert logs are re-keyed and pushed, and duplicates are
  no-ops.

### 8.10 Sign-out and attachments

- **Sign-out**: sync first. If entries are still pending, warn the user. Then delete all of the
  account's local data, the queue and the cursors (F37).
- **Attachments**:
  1. A transaction change carrying a new attachment key must be **applied** before upload starts.
  2. The device asks for `upload-url`, uploads with PUT, then calls `complete`.
  3. If `complete` returns `422 attachment_*`, the server marks the attachment `rejected`. The device
     shows "Receipt couldn't be uploaded" on the transaction.
  4. Other devices download on demand through `download-url`, and cache the file.

## 9. Sequence diagrams

### 9.1 Same field edited offline on two devices

```mermaid
sequenceDiagram
  participant A as Device A
  participant B as Device B
  participant S as Server
  Note over A,B: both have transaction T v6, note = "chai"
  A->>A: note = "chai with Ali" (offline)
  B->>B: note = "tea" (offline)
  B->>S: update T base v6 {note: chai → tea}
  S-->>B: applied, v7
  A->>S: update T base v6 {note: chai → chai with Ali}
  S-->>A: conflict v7 [note: server "tea", mine "chai with Ali"]
  A->>S: pull
  S-->>A: T v7 note = "tea"
  Note over A: inbox: Keep mine / Keep theirs
```

### 9.2 Interrupted push

```mermaid
sequenceDiagram
  participant D as Device
  participant S as Server
  D->>D: persist batch K (key = K)
  D->>S: POST changes (Idempotency-Key K)
  S->>S: commit (seq 1043–1045)
  S--xD: response lost (network)
  D->>S: POST changes (Idempotency-Key K), same body
  S-->>D: stored response for K (no new side effects)
```

### 9.3 Cursor expired, with pending changes

```mermaid
sequenceDiagram
  participant D as Device
  participant S as Server
  D->>S: GET changes?after=12 (cursor older than purgedThroughSeq 900)
  S-->>D: 410 sync_cursor_expired
  D->>S: POST pending changes
  S-->>D: results
  loop pages from after=0
    D->>S: GET changes?after=n
    S-->>D: page (tombstones within retention included)
  end
  D->>D: delete unseen rows; unseen rows with pending edits → "purged" inbox
```

### 9.4 Access revoked

```mermaid
sequenceDiagram
  participant D as Device
  participant S as Server
  D->>S: GET /v1/books/B/changes
  S-->>D: 403 book_access_revoked
  D->>S: GET /v1/books
  alt B not listed
    D->>D: delete B's local data, queue, inbox, cursor; show notice
  else B still listed
    D->>D: back off, retry later, report to Sentry (nothing deleted)
  end
```

## 10. Required scenario tests

Each scenario runs at the API level (xUnit + Testcontainers, with several simulated devices and
members), and in the device engine against a fake server that implements this document. Scenarios
marked **E2E** also run Dart against the real API in CI.

| # | Scenario | Expected result |
|---|---|---|
| S1 | Two devices edit the **same field** offline | Second pusher gets `conflict` with the server value; the inbox offers keep mine / theirs; "keep mine" converges both devices (E2E) |
| S2 | Two devices edit **different fields** offline | Both apply (`applied`, then `merged`); both devices converge to both edits |
| S3 | Delete on A, edit on B | B gets `conflict` `reason: deleted`; "Restore with my edit" restores and applies the edit |
| S4 | Edit on A, delete on B | Delete applies; A's edit already applied isn't reported; both converge to a tombstone |
| S5 | **Interrupted push**: commit succeeds, response lost, same batch retried | Stored response returned; no duplicate rows, versions or seqs (E2E) |
| S6 | Repeated changes re-batched with a new key | `changeId` dedupe returns `duplicate: true`; no double application |
| S7 | Same key, different body | `422 idempotency_key_reused` |
| S8 | **Member removed mid-sync** (API level, editor removed between pull pages) | Next request gets `403 book_access_revoked`; `GET /v1/books` no longer lists the book; the device deletes the book's data and discards its pending changes |
| S9 | Viewer pushes | `403 book_read_only`; nothing applied; device moves the entries to the inbox as `rejected` |
| S10 | Transient 403 while the book is still listed | Nothing deleted; backoff; reported |
| S11 | **Guest upgrade → new account** | Books created through `PUT`; every row uploaded; IDs identical on the server (E2E) |
| S12 | **Guest upgrade → existing account, merge** | Seeded categories map by system key, custom ones by name, tags by UUIDv5 in the target; references remapped; no duplicate categories or tags; totals preserved |
| S13 | Guest upgrade → existing account, separate book · discard | Separate book appears on all devices · discard removes local data after the backup offer |
| S14 | **Cursor expiry with unsynced changes** | Pending changes pushed first; full resync; unseen rows removed; edits to purged rows become `purged` inbox items |
| S15 | **Deterministic-ID collision**: two devices generate the same recurring occurrence | One row; field merge with `generatedBase`; posted-by-one vs pending-by-other merges correctly |
| S16 | Two devices create a book's seeded categories | One set; no duplicates; renames on either side merge |
| S17 | Tag "food" renamed to "meals" on A; B (who never saw it) creates "food" | Same ID; B's create merges into "meals" (documented behavior) |
| S18 | **Dependencies out of order** in a batch (transaction before its new category; subcategory before its parent) | Server orders them; all applied |
| S19 | Reference to a missing entity · dependent change in the same batch | `validation_invalid_reference` · `dependency_rejected` |
| S20 | Merged state invalid (transfer accounts become equal) | Incoming change `rejected` as a whole |
| S21 | Category merged on A; offline B adds a transaction in the old category | Server rewrites the reference to the target; B converges |
| S22 | Concurrent tag add/remove on two devices; concurrent budget amounts for the same and different keys | Sets union correctly; per-key conflicts only on the same key |
| S23 | **Ordering under concurrency**: parallel pushes and a server job write to one book while a reader pulls | Readers never skip a `seq`; final state matches the serial replay |
| S24 | Pagination and initial sync (4,000 transactions) | All pages applied; compressed transfer ≤ 2 MB; cursor equals the last seq |
| S25 | Protocol header missing or unsupported | `426 sync_protocol_unsupported` |
| S26 | Access token expires mid-cycle; refresh retried from the same device within 60 s; reuse after 60 s | Cycle continues; grace returns the same token; reuse after the window revokes the session |
| S27 | Book deleted by its owner, then restored within the grace period; after purge, the owner's second device syncs | Restore works; after purge the second device gets `book_access_revoked`, confirmed, and data removed |
| S28 | Account deleted on another device | `401 auth_account_deactivated`; device signs out and removes the account's data |
| S29 | Device clock 1 day ahead | `createdAt` clamped to server time + 5 min |
| S30 | 501 changes in one batch | `413 sync_batch_too_large` (the device never sends this; tested at the API level) |
| S31 | App killed mid-pull | Page applied completely or not at all; cursor consistent |
| S32 | Foreground sync and WorkManager sync start together | Lease lets one run; the other exits |
| S33 | Local edit then undo before push | Queue entry coalesced away; nothing sent |
| S34 | Edit while a pull brings a newer server version of the same row | Pending field kept on top (rebase); next push conflicts or merges correctly |
| S35 | Attachment: change applied → upload → complete; a bad file (wrong magic bytes or EXIF present); orphan cleanup | `available` on success; `rejected` and the object deleted on a bad file; orphans removed by the job; another device downloads through `download-url` |

## 11. Sync error codes

| HTTP | Code | Device behavior |
|---|---|---|
| 403 | `book_access_revoked` | §8.8 |
| 403 | `book_read_only` | Move the batch's entries to the inbox as `rejected` |
| 404 | `book_not_found` | Treat like `book_access_revoked` (confirm through `GET /v1/books` before deleting anything) |
| 410 | `sync_cursor_expired` | §8.7 |
| 413 | `sync_batch_too_large` | Shouldn't happen; split the batch and report |
| 422 | `idempotency_key_reused` | Report to Sentry; rebuild the batch with a new key |
| 426 | `sync_protocol_unsupported` / `app_version_unsupported` | Forced update |
| 429 | `rate_limited` | Wait for `Retry-After` |
| — (per change) | `validation_*`, `dependency_rejected`, `entity_unknown`, `field_not_writable`, `change_id_reused` | §8.3 |

## 12. Later (not in v1)

- **v1.1 team books**: FCM silent "tickles" trigger pulls, at most one per book per 30 s. Member
  management uses dedicated endpoints; `bookMember` stays read-only in sync. Split shares sync as a
  unit field.
- **v1.1 multi-currency**: `rateToBook`, `toAmount` and `originalAmount` start carrying real values.
  The protocol doesn't change.
- **Protocol 2** is introduced only through an ADR, with the server supporting versions 1 and 2 together.
