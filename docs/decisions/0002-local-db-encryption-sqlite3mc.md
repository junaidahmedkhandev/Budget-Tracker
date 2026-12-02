# 0002. Local database encryption: SQLite3MultipleCiphers

Status: Accepted (owner, 2026-12-02); final configuration pending the Phase 1 spike · Changes: SPEC §18 D1

## Context
SPEC D1 recommended SQLCipher through Drift, if its native libraries were maintained, included FTS5
and supported 16 KB pages. Checked in Phase 0 (2026-12-02):
- `sqlcipher_flutter_libs` has done nothing since 0.7.0.
- Drift ≥ 2.32 with `sqlite3` 3.x chooses the native library through a Dart build hook
  (`hooks: user_defines: sqlite3: source: …`).
- Drift's encryption docs recommend SQLite3MultipleCiphers (`source: sqlite3mc`). They say SQLCipher
  "is no longer supported with a straightforward setup".
- Current versions: drift 2.35.4, sqlite3 3.9.2.
- The hook documentation lists `SQLITE_ENABLE_FTS5` only for the default (non-encrypted) build. It
  says nothing about 16 KB page alignment.

## Decision
1. Use `sqlite3` with `source: sqlite3mc`, with Drift on a background isolate.
2. The key is 32 random bytes, generated on first launch and stored in Android Keystore through
   `flutter_secure_storage`. It's applied with `PRAGMA key` (raw-key form, so no KDF runs at startup,
   if SQLite3MultipleCiphers supports that for the chosen cipher). After opening, `PRAGMA cipher` is
   checked, so an unencrypted build can never be used by mistake.
3. The database directory and the secure-storage preferences are excluded from Android Auto Backup and
   device transfer (`dataExtractionRules` / `fullBackupContent`). A restored phone therefore never has
   a database without its key.
4. If the key is lost or can't open the database:
   - **Signed in**: move the file aside and resync from the server.
   - **Guest**: offer restore from a backup file (F31) or start fresh, with confirmation.
   - An unreadable database is never deleted silently.
5. **The Phase 1 spike must show:**
   - FTS5 works: `PRAGMA compile_options` includes `ENABLE_FTS5`, and an FTS5 table can be created and
     queried. The bundled SQLite is 3.43.0 or later, so a `contentless_delete=1` table works (PLAN §8):
     a DELETE and a full-row UPDATE both change search results.
   - Every `.so` in the APK is 16 KB-aligned.
   - The open time on the reference phone is acceptable for the §15 startup budget.
   - The APK size increase.
   - SQLite3MultipleCiphers' license (expected to be MIT).
6. **Fallbacks, in order:**
   1. Compile SQLite3MultipleCiphers from source through the hook (`source: source` with its
      amalgamation, `SQLITE_ENABLE_FTS5`, NDK r27+, which aligns to 16 KB by default).
   2. Plain SQLite (the default hook build) with Android file-based encryption and app lock.

   Either fallback is recorded by updating this ADR.

## Consequences
- The local backup (F31) can reuse the cipher: `VACUUM INTO` a new file, then `PRAGMA rekey` with a key
  derived from the user's password. That avoids a separate crypto library. Fallback 2 would need the
  `cryptography` package for backups instead.
- Phase 1 appends the spike results to this ADR.
