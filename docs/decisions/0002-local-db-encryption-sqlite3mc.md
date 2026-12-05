# 0002. Local database encryption: SQLite3MultipleCiphers

Status: Accepted (owner, 2026-12-02); configuration final after the Phase 1 spike (host and phone,
2026-12-05) · Changes: SPEC §18 D1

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

### Phone part (stop point 2, 2026-12-05, Redmi Note 11, Android 13, profile build)
`mobile/integration_test/database_spike_test.dart` with `flutter drive --profile`; it uses its own key
names and folder, so the app's key and database are never touched.

| Check | Result |
|---|---|
| Versions | SQLite **3.54.1**, SQLite3 Multiple Ciphers **2.7.1**, the same as the host build (clang 21.0.0) |
| Compile options | `ENABLE_FTS5` and `TEMP_STORE=2` are in the Android build's `PRAGMA compile_options` |
| FTS5 | `contentless_delete=1` works on the phone: a `DELETE` removes the row from the results |
| Open time, normal start | Key read from the Android Keystore, the key checked against the file, the background isolate, unlock and the first read: **7.1 ms median** (5.8–8.8 ms over 10 opens). The same open of an unencrypted file: 2.3 ms median. So the cipher and key handling add about 5 ms, far inside the 4 s cold start (SPEC §15) |
| Open time, new install | Key generated and saved in the Keystore, file and schema created: **220 ms** once. The first launch of the release build showed one 309 ms Keystore call, the same key creation |
| Keystore read | 0.9 ms median once the plugin is warm |
| Cold start | The release build reaches Home in 0.5–0.8 s after ART compilation (`am start -W`, 3 runs), 1.7 s on the very first launch after install |
| Large sort | 40,000 rows (about 9 MB) inserted in 531 ms and sorted in 59 ms against the 2 MB page cache: nothing in `sqlite3.tempDirectory`, nothing next to the database but its journal |
| Encryption | The file (9.7 MB) never contains the inserted text |
| 16 KB alignment | `tool/check_16kb_alignment.pl` passes for all 12 64-bit libraries in the release APK, `libsqlite3mc.so` included; `zipalign -c -P 16` passes |
| APK size change | Against plain SQLite from the same `sqlite3` 3.9.2 release (both SHA-256-checked): arm64-v8a **+295 KB** raw (2,151,792 vs 1,850,176 bytes), **+152 KB** compressed; armeabi-v7a +360 KB raw, +188 KB compressed. Stripped in the APK, `libsqlite3mc.so` is 2.0 MB per 64-bit ABI. Play delivers one ABI, so a user downloads about 150–190 KB more for encryption |
| 32-bit ARM | The release APK installed with `adb install --abi armeabi-v7a` runs on the phone (it supports 32-bit apps) and opens the database the 64-bit build created, so armeabi-v7a `libsqlite3mc.so` works on real hardware |

**The configuration is final**: SQLite3MultipleCiphers with ChaCha20, a raw 32-byte key, `temp_store`
at the build's memory default. Still to check before release (ADR-0026 amendment, no emulators for
now): the open time on a 1 GB Android 7.0 phone.
