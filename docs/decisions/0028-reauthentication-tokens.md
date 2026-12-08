# 0028. Re-authentication tokens: purpose-bound, single-use, in a header

Status: Accepted (owner, 2B plan, 2026-12-07; built in 2B1 push 3) · Changes: PLAN §10.2 (Re-authentication), §10.3, §10.5

## Context
PLAN §10.2 requires a fresh re-authentication before sensitive actions: adding or changing the password,
changing the email, deleting the account, and (from the owner's review of 2B1 push 2) linking and
unlinking Google. A stolen phone or session must not be enough for them. PLAN only said "a 5-minute
`reauthToken`, a JWT with a `purpose` claim". It didn't say what the token is bound to, whether it can be
reused, where it travels, or what stops someone holding a session from guessing the password through
re-auth.

## Decision
- **Purposes**: `change_password`, `change_email`, `delete_account`, `link_google` (password re-auth
  only, because the Google account isn't linked yet) and `unlink_google`. Later phases add `delete_book`
  and `export`. A token works for its own purpose only.
- **Format**: an ES256 JWT signed by the access-token key ring, with header `typ: reauth+jwt` and claims
  `iss`, `aud`, `sub`, `sid`, `purpose`, `jti`, `iat`, `nbf`, `exp` (5 minutes, read with no skew).
  Access tokens require `typ: at+jwt`, so neither kind is ever accepted as the other.
- **Bound to the caller's user and session.** A token from another session or account is refused.
- **Single-use.** The `jti` is inserted into `identity.used_reauth_tokens` in the transaction of the
  action it authorizes (`insert … on conflict do nothing`). A parallel second use waits on the row, then
  inserts nothing and is refused. Rows go after `exp` (2B2's retention job). The endpoint filter also
  refuses a `jti` that's already there, so a used token is refused before the body or the work (2B1 push
  5's matrix).
- **Transport**: only in the `X-Reauth-Token` header, read by an endpoint filter, never in a URL or the
  body, and never logged (`SensitiveData` denies `reauthtoken` and `xreauthtoken`).
- **Errors**: every bad token is `403 auth_reauth_required`. The checks run in this order: 401 (access
  token, session, account) → 403 `auth_email_not_verified` → 403 `auth_reauth_required` → the body's 400s.
  A body that doesn't bind at all (not JSON, or an unknown field) is ASP.NET Core's 400 before the
  filters, whatever the token.
- **Guessing through re-auth**:
  - A wrong password counts toward the same per-address delay as sign-in, with the same atomic claim and
    hashing order, but never with the known-device exemption, which every re-auth caller would have.
  - Wrong passwords also count on the session (`identity.sessions.reauth_failures`). The fifth ends the
    session with the new reason `reauth_failed`, a revocation, so that device then gets the login delay too.
  - A success clears both counts.
  - An account without a password checks the dummy hash and counts the same.
- **Google re-auth** requires the token's `sub` to be linked to the caller's account. It's not a guess, so
  it counts toward neither limit. The authority rule doesn't apply, because nothing is looked up by address.

## Consequences
- Someone holding a stolen session gets at most five password guesses before the session ends, and the
  address's delay applies to them from the fifth failure anywhere.
- The app (2C) re-authenticates right before each sensitive action and sends the token once. A lost
  response means re-authenticating again.
- The same key ring signs both token types: rotating it (PLAN §10.2) covers both.
- 2B2's retention job deletes `used_reauth_tokens` rows after they expire.
