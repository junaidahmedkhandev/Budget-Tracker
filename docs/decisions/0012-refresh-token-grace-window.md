# 0012. Refresh-token grace window of 60 seconds

Status: Accepted (owner, 2026-12-02) · Changes: SPEC F2 (tokens)

## Context
SPEC F2: refresh tokens rotate, and "reusing an old refresh token revokes that whole session". On
patchy mobile data, a refresh response can be lost after the server has already rotated the token. The
app then retries with the old token, and the user gets logged out for nothing.

## Decision
- When a refresh token is used, the server issues a new access and refresh pair and records the
  successor. For **60 seconds**, the successor's plaintext is kept, encrypted with ASP.NET Core Data
  Protection, in `identity.refresh_tokens.successor_protected`. After that it's erased.
- If the **previous** token is presented again **within 60 s, from the same device** (the `deviceId`
  matches the session), the server returns **the same successor** and a fresh access token.
- Reuse **after the window**, or **from a different device**, revokes the whole session
  (`auth_refresh_reuse_detected`) and writes an audit event.
- Access tokens last 15 minutes. Refresh tokens expire after 90 days without use.

## Clarifications (owner, Phase 2 design review, 2026-12-06)
- **The same successor only while it's unused.** The previous token returns the same successor only if
  that successor hasn't been used yet. Once the successor has been used (the device moved on), the
  previous token is a reuse, even within 60 s, and revokes the session.
- **The window is exactly 60 s; the stored copy is gone within about 2 minutes.** The grace check refuses
  anything consumed more than 60 s ago, whatever is stored. The Data-Protected copy is erased when the
  successor is used, and otherwise by a Hangfire job that runs every minute (Hangfire's recurring jobs are
  minute-based), so it stays in the database for about 2 minutes at most.
- The session also has an absolute lifetime of 365 days (PLAN §10.2); after it, refresh fails and the
  user signs in again, keeping local data.

## Consequences
- Lost responses no longer log users out. The app also makes refreshes single-flight, so it doesn't
  race itself.
- Someone who steals the old token *and* sends the right device ID within 60 s gets the same successor
  the real device gets. That's accepted: the window is short, and theft detection still works after it.
- Scenario S26 and the Phase 2 tests cover this.
