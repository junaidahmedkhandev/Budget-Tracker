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

## Phase 1 spike results

### Host part (step 12, 2026-12-02, Windows x64, `flutter test`)
The `sqlite3` 3.9.2 hook with `source: sqlite3mc` downloaded the prebuilt library; nothing was compiled.

| Check | Result |
|---|---|
| Versions | SQLite **3.54.1**, SQLite3 Multiple Ciphers **2.7.1** (`sqlite3mc_version()`) |
| FTS5 | `ENABLE_FTS5` in `PRAGMA compile_options`. A `contentless_delete=1` table with the PLAN §8 tokenizer works: a full-row `UPDATE` and a `DELETE` both change the results |
| Raw key | `PRAGMA key = 'raw:<64 hex digits>'` uses the 32-byte key as is, so the default 64,007 PBKDF2 rounds never run. The docs list raw keys as supported for the default cipher, ChaCha20 (config_sql_pragmas page) |
| Encryption proof | `PRAGMA key` always answers "ok", so the app reads `sqlite_master` (fails on a wrong key) and `PRAGMA cipher_salt` (fails on an unencrypted file). The file header isn't `SQLite format 3`, and a marker string written to the database never appears in the file's bytes. No key and a wrong key both fail. An unencrypted file is refused |
| Temporary files | `TEMP_STORE=2` (memory) is compiled in, and `temp_store` stays at that default (owner, after step 11). Sorting about 9 MB of rows on an unindexed column, against the 2 MB page cache, wrote nothing to `sqlite3.tempDirectory` and nothing next to the database but its journal. The docs say temp files are encrypted (ChaCha20, random keys) since 2.6.0 when the main database is encrypted, but none are written anyway |
| Open time | Open plus a first read: 22 ms on the development PC. Not meaningful for a phone (below) |
| License | MIT, per the license page (https://utelle.github.io/SQLite3MultipleCiphers/docs/license/license_overview/). Bundled third-party parts are ISC, CC0-1.0, Apache-2.0, BSD-3-Clause and public domain, listed in the project's `THIRD_PARTY_NOTICES.md` (not read yet; checked before release, with the store's open-source notices) |
| Tests | 14 in `mobile/test/core/db/encrypted_database_test.dart`. With the `PRAGMA key` line removed, 11 of them fail |

**Key handling as built** (decision points 2–4):
- The key is created and saved in `flutter_secure_storage` **before** the database file exists.
- The database lives in `files/db/kitaab.db`. `data_extraction_rules.xml` (API 31+, cloud backup and device transfer) and `backup_rules.xml` (API 24–30) exclude the `db` folder and flutter_secure_storage's `FlutterSecureStorage.xml` and `FlutterSecureKeyStorage.xml`. A test keeps the rules in step with the code.
- **"No key" and "can't read the key" are different** (owner, after step 12):
  - flutter_secure_storage 11.2.0 defaults to `resetOnError: true`, which on a failed decryption
    **deletes the entry** and returns null, and on a failed cipher migration deletes all data and keys
    (checked in its Android source). The app passes `resetOnError: false` and `migrateWithBackup: true`
    on every call, so failures surface as errors.
  - A read that throws, or returns null while `containsKey` says the entry exists, is **unreadable**.
    So is an entry that isn't a valid key, and a key that doesn't open the file. In all of these the
    file and the key stay exactly as they are; the app shows "Your data can't be opened right now" with
    **Try again**, and reports only the code (`database_unavailable:<reason>[:<plugin code>]`).
    The crash setting lives in the unreadable database, so this report uses the default (on).
  - After two failed retries the screen also offers **Start fresh**, which runs only after the user
    confirms: the file is renamed aside (never deleted), a new key replaces the old one, and the app
    starts empty. Phase 2 adds restore from a backup file and resync to that screen.
  - Only a key that is **truly absent** (no entry) while the file exists counts as lost: the file is
    renamed to `kitaab.db.unreadable-<UTC time>` automatically, a new database starts, and the name is
    saved in `kv_settings` (`db.unreadable_file`) for the Phase 2 recovery choice. In Phase 1 the
    database holds only device settings, so nothing is lost meanwhile.

### Phone part (stop point 2, pending)
The open time on the reference phone and the 1 GB emulator, 16 KB alignment of `libsqlite3mc.so` (arm64-v8a, x86_64), the APK size change, and the Android build's `compile_options` (`ENABLE_FTS5`, `TEMP_STORE=2`).
