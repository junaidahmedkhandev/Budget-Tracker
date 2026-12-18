# 0002. Local database encryption: SQLite3MultipleCiphers

Status: Accepted (owner, 2026-12-02); configuration final after the Phase 1 spike (host and phone,
2026-12-05); amended by the Phase 1 review fixes (key record, 2026-12-05) · Changes: SPEC §18 D1

## Context
SPEC D1 recommended SQLCipher through Drift, if its native libraries were maintained, included FTS5
and supported 16 KB pages. Checked in Phase 0 (2026-12-02):
- `sqlcipher_flutter_libs` has done nothing since 0.7.0.
- Drift ≥ 2.32 with `sqlite3` 3.x chooses the native library through a Dart build hook
  (`hooks: user_defines: sqlite3: source: …`).
- Drift's encryption docs recommend SQLite3MultipleCiphers (`source: sqlite3mc`). They say SQLCipher
  "is no longer supported with a straightforward setup".
- Current versions: drift 2.35.4, sqlite3 3.9.2.
  - Note (2026-12-18): drift is now 2.36.0 (Dependabot's #15, branch `build/deps-2026-12`).
  - Note (2026-12-18): sqlite3 is now 3.9.3 (Dependabot's #18, branch `build/deps-2026-12b`).
    - **The library**: its hook downloads rebuilt prebuilt libraries. They have the same SQLite, the same
      SQLite3 Multiple Ciphers 2.7.1, the same compile options and the same six ciphers.
    - **What's dropped**: exports the app doesn't use (`sqlite3_key`, `sqlite3_rekey`,
      `sqlite3mc_cipher_count` and others). The app keys with `PRAGMA key`.
    - **Still to check**: on the development phone, that a database made by 3.9.2 opens with 3.9.3 (2D stop
      B).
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
    **Superseded**: "a new key replaces the old one" lost the old key. See "Key record and
    non-destructive start fresh" below.
  - Only a key that is **truly absent** (no entry) while the file exists counts as lost: the file is
    renamed to `kitaab.db.unreadable-<UTC time>` automatically, a new database starts, and the name is
    saved in `kv_settings` (`db.unreadable_file`) for the Phase 2 recovery choice. In Phase 1 the
    database holds only device settings, so nothing is lost meanwhile. **Superseded** by the key record
    below (`db.unreadable_file` is no longer written).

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

## Key record and non-destructive start fresh (Phase 1 review fixes, 2026-12-05)

An independent review found that start fresh **overwrote** `db.key.v1`. After `keyUnreadable`, which
may be a temporary Keystore problem, the old key was gone, and the set-aside file could never be
opened, although the confirmation said "without deleting it". Opening also reported every error
(a lock, an I/O error) as `keyMismatch`. Owner's requirement: start fresh must never destroy a key.

### Key entries and the key record
- **No key entry is ever overwritten or deleted.** `db.key.v1` stays as it is. Every new key (a new
  install, a truly absent key, start fresh) goes under a new entry, `db.key.<UTC
  yyyyMMddTHHmmss>.<8 random hex>`. The new entry must be absent before it's written, and it's read
  back after the write, before any database is created with it. `KeyStore` has no delete.
- **The key record**, `files/db/database-keys.json`, says which entry opens which file. It holds entry
  names, never keys. It lives outside the encrypted database, because it's needed exactly when that
  database can't be opened, and inside `db/`, which backup and device transfer exclude:
  `{format: 1, currentKey, setAside: [{file, key, reason, at}], pending}`. `reason` is `startFresh`,
  `keyAbsent` or `legacy`. The current database is always `kitaab.db`.
- **Atomic writes**: the record is written to `database-keys.json.tmp` with `flush: true`, then
  renamed over the record. A killed process leaves the old record or the new one, never a mix.
- **Existing installs are adopted with no writes.** No record means `currentKey: db.key.v1`, so
  `kitaab.db` opens with `db.key.v1` exactly as before. The record is first written when something
  changes. Files the old version set aside (`kitaab.db.unreadable-*`) are then listed with `key: null,
  reason: legacy`, because their keys were already lost.
- **A damaged record** (not valid JSON, or the wrong shape) is reported as `fileDamaged:keyRecord`.
  Start fresh moves it to `database-keys.json.damaged-<stamp>` (never deletes it), and sets `kitaab.db`
  aside with `key: null`. Phase 2's restore can still try every stored `db.key.*` entry on that file.
- `db.unreadable_file` in `kv_settings` is no longer written; the record replaces it.

### Start fresh, in order
1. Read the record. If it has a `pending` set-aside, finish that (steps 4–5); that is the start fresh.
2. Write a new key under a new entry `E_new` and read it back.
3. Write the record with `pending: {target, oldKey: E_old, newKey: E_new, reason, at}`; `currentKey`
   is still `E_old`.
4. Rename `kitaab.db-journal`, `-wal` and `-shm`, then `kitaab.db`, to the target name
   (`kitaab.db.set-aside-<stamp>-<hex>`). A target that already exists is never overwritten.
5. Write the record with `currentKey: E_new`, the set-aside entry `{target, E_old}`, and no `pending`.
6. Open a new, empty `kitaab.db` with `E_new`.

The automatic "key truly absent" path runs the same steps with `reason: keyAbsent`. A new install
writes the key (2), then the record with `currentKey: E_new`, then creates the file (6).

| Killed after | The next start finds | Outcome |
|---|---|---|
| 1 | nothing changed | opens as before |
| 2 | an unused `E_new` entry (harmless, kept) | opens as before with `E_old` |
| 3 | `pending`, no file moved | finishes 4–5, then 6: the user had confirmed start fresh |
| part of 4 | `pending`, some files moved | moves the rest, then 5 and 6 |
| 4 | `pending`, all files moved | 5, then 6 |
| 5 | the new record, no `kitaab.db` | 6 creates it with `E_new` |

Every open finishes a pending set-aside before anything opens `kitaab.db`, and a new database is only
created once nothing is pending, so a finished set-aside never moves a new database, and an old journal
never sits next to a new database. A test kills the process (a hook that throws) after every step and
checks that a database opens and that the old data is either still current or set aside with a key
entry that opens it. This covers a killed process. After a power loss it also relies on the filesystem
keeping renames in order, which ext4 and f2fs do in their default ordered mode.

### Why opening failed
Opening reads the file's first 16 bytes, then classifies by `SqliteException.resultCode`. Errors from
drift's background isolate (`DriftRemoteException`) are unwrapped first. A path counts as existing
whatever its type, so a folder at `kitaab.db` isn't taken for "no database".

| Cause | Reason | Detail (crash code) |
|---|---|---|
| Secure storage can't read the entry, or refuses a write | `keyUnreadable` | plugin code, `write:<code>`, `write:verify` |
| The entry isn't a key | `keyDamaged` | |
| `SQLITE_NOTADB`: a wrong key, or a damaged header (they look the same) | `keyMismatch` | `sqlite:<extended code>` |
| `BUSY`, `LOCKED`, `IOERR`, `CANTOPEN`, or another file-system error | `temporary` | `sqlite:<code>`, `fs:<OS error>` |
| `SQLITE_FULL`, or a file-system error saying no space is left (errno 28 `ENOSPC` on Android; 112 and 39 on Windows, for the tests) | `diskFull` | `sqlite:<code>`, `fs:<OS error>` |
| `SQLITE_CORRUPT`: the key opened the file, but pages are damaged | `fileDamaged` | `sqlite:<code>` |
| An unencrypted file (header `SQLite format 3`) | `fileDamaged` | `plaintext` |
| A damaged key record | `fileDamaged` | `keyRecord` |
| Anything else | `unexpected` | the error's type |

An unencrypted file is never opened as is, because the app would then write data unencrypted. It's
treated as damaged, and kept if the user sets it aside. Crash reports carry
`database_unavailable:<reason>[:<detail>]` only, never a message.

### What the error screen offers
Start fresh no longer destroys anything, and it's offered, always after a confirmation, wherever setting
the data aside can help. Where it can't, the screen says what to do first, and offers Try again only
(owner, second review of these fixes, 2026-12-05).

| Reason | Text | Start fresh offered |
|---|---|---|
| `keyUnreadable`, `keyDamaged`, `keyMismatch` | "secure storage didn't unlock it" | after 2 failed retries |
| `temporary` | "the phone is busy: try again, or restart the phone" | after 3 failed retries |
| `fileDamaged` | "the file looks damaged; it's kept" | at once, next to Retry |
| `diskFull` | "storage is full: free up some space, then try again" | never: setting the data aside frees nothing, and a new database needs space too |
| `unexpected` | "update the app from the Play Store, then try again" | never: most likely a bug (a failing migration in a new version, say), which an update fixes |
| A startup failure outside the database (files folder, app version) | "The app couldn't start" | never: setting the data aside can't fix it |

Failed retries are counted across reasons, and the screen shows the latest one. A user whose
`unexpected` failure an update doesn't fix stays on this screen, with the data untouched, until Phase 2
adds restore and resync to it. The start-fresh text says what happens: the app starts empty, and the
old data stays on the phone, set aside and not deleted, until the app is uninstalled or its storage
cleared.

### Consequences
- Phase 2's restore reads the record to find each set-aside file's key entry. Deleting a set-aside file
  there also deletes its key entry, so keys don't pile up (PROGRESS). Key entries left unused by an
  interrupted run are rare and are kept.
- Each new key costs one extra Keystore read (the read-back), about 1 ms (the spike's measurements).

## Recovery on the device (2C push 6, 2026-12-14)

2C adds what the Consequences above left to Phase 2: the damaged record rebuilt, the set-aside data
restored or deleted, and "Set aside and sign in" on the error screen (2C plan §2.3; named
"Sign in to restore" until push 6c, renamed by the owner because nothing comes back from the account before sync).

### `KeyStore` can list and delete
- `databaseKeyNames()` lists the stored `db.key.*` entry names. Android's secure storage has no way to
  list names only, so it reads every entry (`readAll`) and keeps the names; the values are dropped at
  once. A failure fails the whole list (`KeyStoreFailed('list', <plugin code>)`, reported as
  `keyUnreadable:list:<code>`).
- `delete(name)` exists for one case only: deleting a set-aside file the user chose to delete removes
  its key entry, if nothing else uses it. **No other path deletes or overwrites a key entry.** The rule
  "a key is never destroyed while data it opens is kept" stands.

### A damaged record is rebuilt
When the record is damaged and `kitaab.db` exists, opening tries every stored entry on `kitaab.db`
before reporting `fileDamaged:keyRecord`. **Each key is tried on copies only** (owner's push 6 review,
2026-12-14; first version below):
- **What the source shows** (SQLite 3.54.1 in SQLite3 Multiple Ciphers 2.7.1, the release the app
  builds with; `src/sqlite3mc_vfs.c`, `src/cipher_chacha20.c`, `src/sqlite3.c`):
  - The cipher sits in a VFS, so journal records are decrypted with the connection's key while SQLite
    rolls a hot journal back (`mcReadMainJournal`). Its "hot journal guard" only acts when no key is set.
  - A page whose MAC fails gives `SQLITE_NOTADB` for page 1 and **`SQLITE_CORRUPT` for any other page**
    (`DecryptPageChaCha20Cipher`).
  - With a hot journal, SQLite rolls back before it reads page 1 (`sqlite3PagerSharedLock`, then
    `pager_playback`). Playback first **truncates the file** to the size the journal header records
    (`pager_truncate(pPager, mxPg)`; the header isn't encrypted), then stops at the first record that
    fails to decrypt. It writes no page and keeps the journal (`pager_end_transaction` runs only on
    success).
  - So **a wrong key on a file with a hot journal ends in `SQLITE_CORRUPT`** whenever the journal's first
    record isn't page 1, which the first version counted as a match: it would have recorded the wrong key.
    The wrong key also cut the uncommitted pages off the real file. That is the same truncation the right
    key's rollback makes, and it doesn't harm committed data, but it is a write by a wrong key.
  - Checked on the real library by a test that builds a real hot journal (below): `SQLITE_CORRUPT`, the
    file cut back to its committed size, the journal unchanged, and the right key still rolling back.
- **The check now** (`_firstOpening`), in a scratch folder `db/key-check-<stamp>-<hex>/`:
  1. A copy of the file **alone** is opened **read-only** with each key. Without a journal, the first page
     decrypted is page 1, so a wrong key always ends in `SQLITE_NOTADB`. A key that gets past page 1 is the
     right one: a match (`SQLITE_CORRUPT` here means damaged pages, still a match, as before).
  2. If no key opened it cleanly and the file has a journal (a crash can leave page 1 half-written):
     fresh copies of the file **and** its journal are opened read-write with the damaged match from step 1,
     or else with each key. Only a clean open, rollback included, counts here, because `SQLITE_CORRUPT` is
     what a wrong key gives with a journal.
  3. The real files are then opened only with the key that matched, as every normal open is.
  - The scratch folder is deleted at the end of the check; one a killed process left is deleted by the next
    open (`openEncryptedDatabase`, `startFreshDatabase`), before anything else runs. A copy that can't be
    made (a full disk, say) fails the check: the real files are untouched, and the failure is reported like
    any other open failure (`diskFull:fs:28`, …), never as "no key opens it", so start fresh can't set a
    file aside without its key.
  - It costs one copy of the database per check (plus one of the file and its journal per key tried in
    step 2). The check runs only when the record is damaged, and when a set-aside file is restored.
- **First version** (push 6, replaced): each key opened the real file read-write, and `SQLITE_CORRUPT`
  counted as a match.
- If an entry opens it: (1) the damaged record is **copied** to `database-keys.json.damaged-<stamp>`
  (a copy, never overwriting one that exists), then (2) a new record is written atomically:
  `currentKey` is that entry, and `setAside` lists the set-aside files in the folder, each with the
  entry that opens it (or `null`), reason `recordRebuilt` (`legacy` for `kitaab.db.unreadable-*`), the
  time read from the file name. Killed after (1), the next open rebuilds again; the extra copy is
  harmless.
- If none opens it and an entry couldn't be read, the error is `keyUnreadable` (one of them may open it
  once the storage recovers). Otherwise `fileDamaged:keyRecord` as before, and nothing changed.
- **Start fresh with a damaged record now copies it too, instead of moving it.** The old order (move the
  record, then write `pending`) had a gap: killed between the two, the next start found no record,
  adopted `db.key.v1` as current and could set `kitaab.db` aside automatically as `keyAbsent` under the
  wrong key. With a copy, the damaged record stays in place until the new record replaces it
  atomically. The new record names the entry that opens `kitaab.db` (if any) as the old key, so the
  set-aside file can be restored.

### Restore, in order
Restore makes a set-aside file `F` current again, after a confirmation. First, with nothing written:
`F` must be in the record and on disk, its entry must hold a key, and that key must open `F`, checked
on copies as above (a damaged match refuses it as damaged). Otherwise it's refused with `gone`,
`noKey`, `keyUnreadable`, `keyDoesNotOpen` or `damaged`, and nothing changes. Then:
1. The record gets `pending: {target, oldKey: current, newKey: F's entry, reason: replaced, at,
   restoreFrom: F}`.
2. The current database's journals, then `kitaab.db`, are renamed to `target` (start fresh's step 4).
3. The record gets `currentKey: F's entry`, the old database in `setAside` (`replaced`), `F` removed
   from `setAside`, and `restoring: F`.
4. `F`'s journals, then `F`, are renamed to `kitaab.db` (`-journal`, `-wal`, `-shm`).
5. The record drops `restoring`.

Every open finishes a `pending`, then a `restoring`, before anything opens `kitaab.db`, so a kill after
any step ends with `F` current and the old database set aside with its key (the user had confirmed).
A start fresh that finds an unfinished restore finishes it first, then sets the restored database aside.
The running app restarts on the result: it closes its database, then runs the startup again.

### Delete, in order
After a confirmation: `F`'s journals, then `F`; then its key entry, **only if no other line uses it**
(not `currentKey`, not another set-aside file); then the record without `F`'s line. Lines whose file
is already gone (an earlier delete was interrupted) are swept in the same run. A kill after any step
leaves a line whose file is gone (hidden from the list, swept by the next delete) or an unused key
entry (harmless). Delete refuses to run while a set-aside or restore is unfinished.

### Kill tests
The hook now also fires after `recordCopied`, `fileRestored`, `fileDeleted`, `keyDeleted` and
`keyCheckCopied` (a key check's scratch copy). Tests kill the rebuild, restore and delete after every step
and check that the next start opens and that no data lost its key. With a real hot journal, a damaged
record and a wrong key listed first, they also check after every step that the real files are as they were
(the uncommitted pages and the journal still there) and that the next start deletes the copies and records
the right key.

### The error screen
| Reason | "Set aside and sign in" | Set-aside data |
|---|---|---|
| every database reason except `diskFull` | at once, after a confirmation: start fresh's steps, then the app opens on a screen that offers Sign in (or, already signed in, says so). The books come back only once sync arrives (Phase 3), and the text promises nothing sooner | when any set-aside file exists |
| `diskFull` | never: setting the data aside frees nothing, and a new database needs space (as start fresh) | as above |
| a failure outside the database | never | never |

The set-aside data list, restore and delete need nothing from the database, so the error screen and
Settings share one screen. Settings shows its row only while something is set aside. A restore that
fails at its restart ends on the error screen with the new reason.

### Consequences
- The rebuild and the set-aside list cost one Keystore read per stored entry, and one open per entry
  and file (only on a damaged record).
- Deleting a set-aside file is the only irreversible action in the folder. It asks first and says so.
- **The normal open still opens the real files with the recorded key** (not a copy): that key is the
  right one unless the Keystore entry changed under it (`keyMismatch`). If it is wrong *and* a hot journal
  exists, the source above means the open ends in `SQLITE_CORRUPT`, so the screen says `fileDamaged`
  instead of `keyMismatch`, and the uncommitted pages are cut off as the right key's rollback would cut
  them. No committed page is written and the journal is kept, so nothing is lost, and both reasons offer
  start fresh with the file kept. **Accepted by the owner** (push 6b review, 2026-12-14): left as it is.
