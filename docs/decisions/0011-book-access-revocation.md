# 0011. Local book data is deleted only on a confirmed revocation

Status: Accepted (owner, 2026-12-02) · Changes: SPEC §9 (access loss)

## Context
SPEC §9 said that "a `403` for a book makes the device delete that book's local data", discarding any
unsynced changes. An authorization bug, a misrouted request or a proxy error returning `403` could then
wipe a user's book, including changes that exist nowhere else.

## Decision
- **The server** returns `403` with ProblemDetails code **`book_access_revoked`** only when the caller
  *was* a member and no longer is: removed, left, or the book was purged after deletion. Callers who
  were never members get `404 book_not_found`. Viewers trying to write get `403 book_read_only`.
- **The device** starts the deletion process only on `book_access_revoked` (or `book_not_found` for a
  book it has locally), and **only after `GET /v1/books` confirms the book is no longer listed**:
  - If the book is absent: delete its local data, its pending changes (discarded, as the spec says),
    its inbox items and its cursor, and show a notice.
  - If it's still listed: treat the error as transient. Back off, retry, and report to Sentry.
- No other status code ever deletes local data.

## Consequences
- A server bug can't wipe data unless it also drops the book from `GET /v1/books`.
- Scenarios S8, S10 and S27 cover this (`contracts/sync-protocol.md` §8.8 and §10).
