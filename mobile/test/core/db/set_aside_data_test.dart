import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/map_key_store.dart';

/// The database error screen's recovery (2C plan §2.3, ADR-0002 amendment):
/// a damaged key record rebuilt from the stored key entries, and the
/// set-aside data restored or deleted. Every step can be interrupted.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory files;
  late MapKeyStore keys;

  setUp(() {
    files = Directory.systemTemp.createTempSync('kitaab_files');
    keys = MapKeyStore();
  });
  tearDown(() => files.deleteSync(recursive: true));

  Directory folder() => Directory('${files.path}/db');
  File inFolder(String name) => File('${folder().path}/$name');
  File recordFile() => inFolder(databaseKeyRecordFileName);
  DatabaseKeyRecord? record() => DatabaseKeyRecordFile(folder()).read();
  List<String> folderNames() =>
      folder().listSync().map((entry) => entry.uri.pathSegments.last).toList()
        ..sort();

  AppDatabase openWith(File file, DatabaseKey key) => AppDatabase(
    NativeDatabase(
      file,
      setup: (database) {
        unlockConnection(database, key);
        configureConnection(database);
      },
    ),
  );

  Future<String?> probeOf(AppDatabase database) async {
    try {
      return (await LocalSettingsStore(database).readAll())['probe'];
    } finally {
      await database.close();
    }
  }

  /// The `probe` setting in [file], opened with the key stored in [entry].
  Future<String?> probeIn(File file, String entry) =>
      probeOf(openWith(file, DatabaseKey.tryParse(keys.values[entry])!));

  Future<String?> openAndProbe() async => await probeOf(
    AppDatabase(
      (await openEncryptedDatabase(filesDirectory: files, keys: keys)).executor,
    ),
  );

  Future<void> writeProbe(OpenedDatabase opened, String probe) async {
    final database = AppDatabase(opened.executor);
    await LocalSettingsStore(database).write('probe', probe);
    await database.close();
  }

  /// `first` set aside by a start fresh, then `second` current: the record
  /// lists one set-aside file with the key that opens it.
  Future<void> createOneSetAside() async {
    await writeProbe(
      await openEncryptedDatabase(filesDirectory: files, keys: keys),
      'first',
    );
    // An empty journal: never hot, but it has to move with its file.
    inFolder('$databaseFileName-journal').createSync();
    await writeProbe(
      await startFreshDatabase(filesDirectory: files, keys: keys),
      'second',
    );
  }

  Future<List<SetAsideFile>> list() =>
      listSetAsideDatabases(filesDirectory: files);

  Matcher unavailable(DatabaseUnavailableReason reason, [String? detail]) =>
      throwsA(
        isA<DatabaseUnavailable>()
            .having((e) => e.reason, 'reason', reason)
            .having(
              (e) => e.detail,
              'detail',
              detail == null ? anything : equals(detail),
            ),
      );

  /// Runs [action] once to count its steps, then for every step: builds the
  /// same start with [arrange], kills [action] after that step, and runs
  /// [check] on what's left.
  Future<void> killAtEveryStep({
    required Future<void> Function() arrange,
    required Future<void> Function(DatabaseStepHook hook) action,
    required Future<void> Function(int killAt) check,
  }) async {
    await arrange();
    var steps = 0;
    await action((_) => steps++);
    expect(steps, greaterThanOrEqualTo(2));

    for (var killAt = 1; killAt <= steps; killAt++) {
      files
        ..deleteSync(recursive: true)
        ..createSync();
      keys = MapKeyStore();
      await arrange();
      var seen = 0;
      await expectLater(
        action((step) {
          if (++seen == killAt) {
            throw _Killed(step);
          }
        }),
        throwsA(anything),
        reason: 'killed at step $killAt',
      );
      await check(killAt);
    }
  }

  group('a damaged key record', () {
    test('is rebuilt when a stored key entry opens the database: the same '
        'data opens, the damaged record is kept, and the set-aside files are '
        'listed with their keys', () async {
      await createOneSetAside();
      final before = record()!;
      const damaged = '{"format":1,"currentKey":"db.k';
      recordFile().writeAsStringSync(damaged);

      expect(await openAndProbe(), 'second');

      final rebuilt = record()!;
      expect(rebuilt.currentKey, before.currentKey);
      final aside = rebuilt.setAside.single;
      expect(aside.file, before.setAside.single.file);
      expect(aside.key, before.setAside.single.key);
      expect(aside.reason, SetAsideReason.recordRebuilt);
      expect(aside.at, isNotNull);
      expect(
        aside.at!.difference(before.setAside.single.at!).inSeconds.abs(),
        lessThanOrEqualTo(1),
      );
      final copies = folderNames().where(
        (name) => name.startsWith('$databaseKeyRecordFileName.damaged-'),
      );
      expect(inFolder(copies.single).readAsStringSync(), damaged);
      expect(await probeIn(inFolder(aside.file), aside.key!), 'first');
    });

    test('that no stored key entry can replace is reported, and nothing '
        'changes', () async {
      await createOneSetAside();
      final current = record()!.currentKey;
      keys.values.remove(current);
      recordFile().writeAsStringSync('{not json');
      final names = folderNames();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.fileDamaged, 'keyRecord'),
      );
      expect(folderNames(), names);
      expect(recordFile().readAsStringSync(), '{not json');
    });

    test('set aside by start fresh keeps the key that opens the database, '
        'when one does by then (an unreadable entry that recovered)', () async {
      await createOneSetAside();
      final current = record()!.currentKey;
      recordFile().writeAsStringSync('{not json');

      await writeProbe(
        await startFreshDatabase(filesDirectory: files, keys: keys),
        'third',
      );

      final after = record()!;
      expect(after.currentKey, isNot(current));
      final startFresh = after.setAside.singleWhere(
        (entry) => entry.reason == SetAsideReason.startFresh,
      );
      expect(startFresh.key, current);
      expect(await probeIn(inFolder(startFresh.file), current), 'second');
      // The file set aside before is found again, with its key.
      final rebuilt = after.setAside.singleWhere(
        (entry) => entry.reason == SetAsideReason.recordRebuilt,
      );
      expect(await probeIn(inFolder(rebuilt.file), rebuilt.key!), 'first');
      expect(
        folderNames().where(
          (name) => name.startsWith('$databaseKeyRecordFileName.damaged-'),
        ),
        hasLength(1),
      );
      expect(await openAndProbe(), 'third');
    });

    test('with an unreadable key entry and none that opens the database is '
        'unreadable: it may work later, and nothing changes', () async {
      await createOneSetAside();
      final current = record()!.currentKey;
      keys
        ..values.remove(current)
        ..unreadable[current] = 'read_null';
      recordFile().writeAsStringSync('{not json');
      final names = folderNames();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyUnreadable, 'read_null'),
      );
      expect(folderNames(), names);
    });

    test('when the storage cannot list its entries is unreadable, with the '
        'code only', () async {
      await createOneSetAside();
      recordFile().writeAsStringSync('{not json');
      keys.listFailureCode = 'Exception encountered';

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(
          DatabaseUnavailableReason.keyUnreadable,
          'list:Exception encountered',
        ),
      );
    });

    test('killed between any two steps of the rebuild, the next start opens '
        'the same data', () async {
      await killAtEveryStep(
        arrange: () async {
          await createOneSetAside();
          recordFile().writeAsStringSync('{not json');
        },
        action: (hook) async {
          final opened = await openEncryptedDatabase(
            filesDirectory: files,
            keys: keys,
            debugAfterStep: hook,
          );
          await opened.executor.close();
        },
        check: (killAt) async {
          expect(await openAndProbe(), 'second', reason: 'step $killAt');
          final aside = record()!.setAside.single;
          expect(
            await probeIn(inFolder(aside.file), aside.key!),
            'first',
            reason: 'step $killAt',
          );
        },
      );
    });
  });

  // Owner's push 6 review: a wrong key tried on a database with a hot
  // journal. In SQLite3 Multiple Ciphers 2.7.1 it fails the first journal
  // record that isn't page 1 with SQLITE_CORRUPT (not SQLITE_NOTADB), after
  // SQLite has truncated the file; so keys are tried on copies only.
  group('a hot journal', () {
    const wrongName = 'db.key.00000000T000000.00000000';
    final wrong = DatabaseKey.generate();
    late String rightName;
    late DatabaseKey right;
    late int committedSize;
    late int hotSize;

    File db() => inFolder(databaseFileName);
    File journal() => inFolder('$databaseFileName-journal');
    List<String> keyChecks() =>
        folderNames().where((name) => name.startsWith('key-check-')).toList();

    /// `kitaab.db` with `probe` committed as "committed", then a
    /// transaction that changed it to "uncommitted" and added about 300
    /// pages, stopped before its commit: the database and its journal as a
    /// crash leaves them (copied while the transaction was open, which the
    /// original then rolled back). A small page cache makes SQLite write the
    /// changed pages to the file before the commit.
    Future<void> createHotJournal() async {
      await writeProbe(
        await openEncryptedDatabase(filesDirectory: files, keys: keys),
        'committed',
      );
      rightName = record()!.currentKey;
      right = DatabaseKey.tryParse(keys.values[rightName])!;
      committedSize = db().lengthSync();
      final held = Directory('${files.path}/held')..createSync();
      final writer = sqlite3.open(db().path);
      try {
        unlockConnection(writer, right);
        writer
          ..execute('PRAGMA cache_size = 2')
          ..execute('BEGIN')
          ..execute(
            "UPDATE kv_settings SET value = 'uncommitted' "
            "WHERE key = 'probe'",
          )
          ..execute('CREATE TABLE filler(x BLOB)');
        for (var i = 0; i < 300; i++) {
          writer.execute('INSERT INTO filler VALUES (randomblob(1000))');
        }
        db().copySync('${held.path}/db');
        journal().copySync('${held.path}/journal');
        writer.execute('ROLLBACK');
      } finally {
        writer.close();
      }
      File('${held.path}/db').copySync(db().path);
      File('${held.path}/journal').copySync(journal().path);
      held.deleteSync(recursive: true);
      hotSize = db().lengthSync();
    }

    /// The files really hold a half-written change that the right key rolls
    /// back: the uncommitted pages reached the file, and on a copy of the
    /// pair the right key reads the committed data, removes the journal and
    /// shrinks the file back. So the tests below can't pass on files that
    /// need no rollback.
    void expectHot() {
      expect(hotSize, greaterThan(committedSize + 200 * 1024));
      expect(journal().existsSync(), isTrue);
      final proof = Directory('${files.path}/proof')..createSync();
      try {
        final copy = File('${proof.path}/$databaseFileName');
        db().copySync(copy.path);
        journal().copySync('${copy.path}-journal');
        final reader = sqlite3.open(copy.path);
        try {
          unlockConnection(reader, right);
          expect(
            reader
                .select("SELECT value FROM kv_settings WHERE key = 'probe'")
                .single['value'],
            'committed',
          );
          expect(
            reader.select(
              "SELECT name FROM sqlite_master WHERE name = 'filler'",
            ),
            isEmpty,
          );
        } finally {
          reader.close();
        }
        expect(File('${copy.path}-journal').existsSync(), isFalse);
        expect(copy.lengthSync(), committedSize);
      } finally {
        proof.deleteSync(recursive: true);
      }
    }

    /// A damaged record, and a wrong key entry listed before the right one.
    Future<void> arrangeRebuild() async {
      await createHotJournal();
      keys.values[wrongName] = wrong.hex;
      recordFile().writeAsStringSync('{not json');
    }

    test('a wrong key on it fails with SQLITE_CORRUPT and truncates the '
        'file, which is why keys are tried on copies', () async {
      await createHotJournal();
      expectHot();
      final journalBytes = journal().readAsBytesSync();

      final opener = sqlite3.open(db().path);
      try {
        expect(
          () => unlockConnection(opener, wrong),
          throwsA(
            isA<SqliteException>().having(
              (e) => e.resultCode,
              'resultCode',
              SqlError.SQLITE_CORRUPT,
            ),
          ),
        );
      } finally {
        opener.close();
      }
      // SQLite cut the uncommitted pages off before it found the key wrong;
      // the journal is kept, so the right key still rolls back.
      expect(db().lengthSync(), committedSize);
      expect(journal().readAsBytesSync(), journalBytes);
      expect(await openAndProbe(), 'committed');
    });

    test(
      'with a damaged key record, a wrong key tried first is never '
      'recorded: the right one is, and the last committed data opens',
      () async {
        await arrangeRebuild();
        expectHot();
        expect((await keys.databaseKeyNames()).first, wrongName);

        expect(await openAndProbe(), 'committed');

        expect(record()!.currentKey, rightName);
        expect(journal().existsSync(), isFalse);
        expect(keyChecks(), isEmpty);
        final reader = openWith(db(), right);
        try {
          expect(
            await reader
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE name = 'filler'",
                )
                .get(),
            isEmpty,
          );
        } finally {
          await reader.close();
        }
      },
    );

    test('killed between any two steps of the rebuild, the real files are '
        'as they were, and the next start deletes the copies and opens the '
        'committed data with the right key', () async {
      await killAtEveryStep(
        arrange: arrangeRebuild,
        action: (hook) async {
          final opened = await openEncryptedDatabase(
            filesDirectory: files,
            keys: keys,
            debugAfterStep: hook,
          );
          await opened.executor.close();
        },
        check: (killAt) async {
          // Only the open after the record names the right key rolls back.
          expect(db().lengthSync(), hotSize, reason: 'step $killAt');
          expect(journal().existsSync(), isTrue, reason: 'step $killAt');

          expect(await openAndProbe(), 'committed', reason: 'step $killAt');
          expect(record()!.currentKey, rightName, reason: 'step $killAt');
          expect(keyChecks(), isEmpty, reason: 'step $killAt');
        },
      );
    });

    test('a key check that cannot make its copy (a full disk) is reported '
        'like any other open failure, and changes nothing', () async {
      await arrangeRebuild();
      void diskFull(DatabaseStep step) {
        if (step == DatabaseStep.keyCheckCopied) {
          throw const FileSystemException(
            'copy',
            'kitaab.db',
            OSError('No space left on device', 28),
          );
        }
      }

      await expectLater(
        openEncryptedDatabase(
          filesDirectory: files,
          keys: keys,
          debugAfterStep: diskFull,
        ),
        unavailable(DatabaseUnavailableReason.diskFull, 'fs:28'),
      );
      await expectLater(
        startFreshDatabase(
          filesDirectory: files,
          keys: keys,
          debugAfterStep: diskFull,
        ),
        unavailable(DatabaseUnavailableReason.diskFull, 'fs:28'),
      );

      expect(recordFile().readAsStringSync(), '{not json');
      expect(db().lengthSync(), hotSize);
      expect(journal().existsSync(), isTrue);
      expect(
        folderNames().where((name) => name.contains('.damaged-')),
        isEmpty,
      );
      expect(keyChecks(), isEmpty);
      expect(await openAndProbe(), 'committed');
    });

    test('a set-aside file with a hot journal is checked on copies, then '
        'restored with its key, and its committed data opens', () async {
      await createHotJournal();
      expectHot();
      await (await startFreshDatabase(
        filesDirectory: files,
        keys: keys,
      )).executor.close();
      final aside = record()!.setAside.single;
      final asideSize = inFolder(aside.file).lengthSync();
      expect(asideSize, hotSize);

      expect(
        await checkSetAsideRestorable(
          filesDirectory: files,
          keys: keys,
          file: aside.file,
        ),
        isNull,
      );
      expect(inFolder(aside.file).lengthSync(), asideSize);
      expect(inFolder('${aside.file}-journal').existsSync(), isTrue);
      expect(keyChecks(), isEmpty);

      await (await restoreSetAsideDatabase(
        filesDirectory: files,
        keys: keys,
        file: aside.file,
      )).executor.close();
      expect(await openAndProbe(), 'committed');
      expect(record()!.currentKey, rightName);
    });
  });

  group('the set-aside list', () {
    test('shows each file with its reason, time, size and whether it has a '
        'key', () async {
      await createOneSetAside();
      final entry = record()!.setAside.single;

      final listed = (await list()).single;
      expect(listed.file, entry.file);
      expect(listed.reason, SetAsideReason.startFresh);
      expect(listed.at, entry.at);
      expect(listed.hasKey, isTrue);
      expect(listed.bytes, inFolder(entry.file).lengthSync());
    });

    test('on an install from before the key record, lists the old files with '
        'no key, and writes nothing', () async {
      folder().createSync(recursive: true);
      inFolder('$databaseFileName.unreadable-1').writeAsStringSync('x');
      inFolder('$databaseFileName.unreadable-1-journal')
          .writeAsStringSync('yy');

      final listed = (await list()).single;
      expect(listed.reason, SetAsideReason.legacy);
      expect(listed.hasKey, isFalse);
      expect(listed.bytes, 3);
      expect(recordFile().existsSync(), isFalse);
    });

    test('leaves out a file that is no longer there', () async {
      await createOneSetAside();
      inFolder(record()!.setAside.single.file).deleteSync();

      expect(await list(), isEmpty);
    });

    test('a damaged record is reported', () async {
      folder().createSync(recursive: true);
      recordFile().writeAsStringSync('{not json');

      await expectLater(
        list(),
        unavailable(DatabaseUnavailableReason.fileDamaged, 'keyRecord'),
      );
    });
  });

  group('restore', () {
    Future<OpenedDatabase> restore(String file, {DatabaseStepHook? hook}) =>
        restoreSetAsideDatabase(
          filesDirectory: files,
          keys: keys,
          file: file,
          debugAfterStep: hook,
        );

    test('makes the set-aside data current and sets the current data aside, '
        'each with the key that opens it', () async {
      await createOneSetAside();
      final before = record()!;
      final restored = before.setAside.single;

      expect(
        await probeOf(AppDatabase((await restore(restored.file)).executor)),
        'first',
      );

      final after = record()!;
      expect(after.currentKey, restored.key);
      expect(after.pending, isNull);
      expect(after.restoring, isNull);
      final replaced = after.setAside.single;
      expect(replaced.reason, SetAsideReason.replaced);
      expect(replaced.key, before.currentKey);
      expect(await probeIn(inFolder(replaced.file), replaced.key!), 'second');
      expect(inFolder(restored.file).existsSync(), isFalse);
      expect(inFolder('${restored.file}-journal').existsSync(), isFalse);
      expect(inFolder('$databaseFileName-journal').existsSync(), isTrue);
      expect(await openAndProbe(), 'first');
      expect(keys.deleted, isEmpty);
    });

    test('is refused, changing nothing, when no key opens the file', () async {
      await createOneSetAside();
      final entry = record()!.setAside.single;
      final names = folderNames();
      final recordText = recordFile().readAsStringSync();

      Future<SetAsideRestoreProblem?> check([String? file]) =>
          checkSetAsideRestorable(
            filesDirectory: files,
            keys: keys,
            file: file ?? entry.file,
          );

      expect(await check(), isNull);
      expect(
        await check('kitaab.db.set-aside-other'),
        SetAsideRestoreProblem.gone,
      );

      keys.unreadable[entry.key!] = 'read_null';
      expect(await check(), SetAsideRestoreProblem.keyUnreadable);
      await expectLater(
        restore(entry.file),
        unavailable(
          DatabaseUnavailableReason.keyUnreadable,
          'setAside:keyUnreadable:read_null',
        ),
      );
      keys.unreadable.clear();

      final value = keys.values.remove(entry.key)!;
      expect(await check(), SetAsideRestoreProblem.noKey);
      keys.values[entry.key!] = DatabaseKey.generate().hex;
      expect(await check(), SetAsideRestoreProblem.keyDoesNotOpen);
      await expectLater(
        restore(entry.file),
        unavailable(
          DatabaseUnavailableReason.keyMismatch,
          'setAside:keyDoesNotOpen',
        ),
      );
      keys.values[entry.key!] = value;

      expect(folderNames(), names);
      expect(recordFile().readAsStringSync(), recordText);
      expect(await openAndProbe(), 'second');
    });

    test('of a file with no key entry is refused', () async {
      folder().createSync(recursive: true);
      inFolder('$databaseFileName.unreadable-1').writeAsStringSync('x');

      expect(
        await checkSetAsideRestorable(
          filesDirectory: files,
          keys: keys,
          file: '$databaseFileName.unreadable-1',
        ),
        SetAsideRestoreProblem.noKey,
      );
    });

    test('killed between any two steps, the next start opens one of the two '
        'databases, and the other is set aside with its key', () async {
      late String restoredFile;
      await killAtEveryStep(
        arrange: () async {
          await createOneSetAside();
          restoredFile = record()!.setAside.single.file;
        },
        action: (hook) async {
          final opened = await restore(restoredFile, hook: hook);
          await opened.executor.close();
        },
        check: (killAt) async {
          final current = await openAndProbe();
          final after = record()!;
          expect(after.pending, isNull, reason: 'step $killAt');
          expect(after.restoring, isNull, reason: 'step $killAt');
          final aside = after.setAside.single;
          expect(
            await probeIn(inFolder(aside.file), aside.key!),
            current == 'first' ? 'second' : 'first',
            reason: 'step $killAt',
          );
        },
      );
    });

    test('a start fresh after an interrupted restore finishes it, then sets '
        'the restored data aside too', () async {
      await createOneSetAside();
      final restoredFile = record()!.setAside.single.file;
      await expectLater(
        restore(
          restoredFile,
          hook: (step) {
            if (step == DatabaseStep.setAsideRecorded) {
              throw _Killed(step);
            }
          },
        ),
        throwsA(isA<DatabaseUnavailable>()),
      );

      final fresh = AppDatabase(
        (await startFreshDatabase(filesDirectory: files, keys: keys)).executor,
      );
      expect(await probeOf(fresh), isNull);

      final asides = record()!.setAside;
      expect(asides, hasLength(2));
      expect(
        {
          for (final aside in asides)
            await probeIn(inFolder(aside.file), aside.key!),
        },
        {'first', 'second'},
      );
    });
  });

  group('delete', () {
    Future<void> delete(String file, {DatabaseStepHook? hook}) =>
        deleteSetAsideDatabase(
          filesDirectory: files,
          keys: keys,
          file: file,
          debugAfterStep: hook,
        );

    test('removes the file, its journals, its key entry and its line in the '
        'record, and nothing else', () async {
      await createOneSetAside();
      final current = record()!.currentKey;
      final entry = record()!.setAside.single;

      await delete(entry.file);

      expect(inFolder(entry.file).existsSync(), isFalse);
      expect(inFolder('${entry.file}-journal').existsSync(), isFalse);
      expect(keys.deleted, [entry.key]);
      expect(record()!.setAside, isEmpty);
      expect(record()!.currentKey, current);
      expect(await openAndProbe(), 'second');
      expect(await list(), isEmpty);
    });

    test('never removes a key entry something else still uses', () async {
      await createOneSetAside();
      final now = record()!;
      final entry = now.setAside.single;
      // A second line for the current key, as an older record could hold.
      const copy = '$databaseFileName.set-aside-20260101T000000-00000000';
      inFolder(entry.file).copySync(inFolder(copy).path);
      await DatabaseKeyRecordFile(folder()).write(
        DatabaseKeyRecord(
          currentKey: now.currentKey,
          setAside: [
            entry,
            SetAsideDatabase(
              file: copy,
              key: now.currentKey,
              reason: SetAsideReason.legacy,
            ),
            SetAsideDatabase(
              file: '$copy-twin',
              key: entry.key,
              reason: SetAsideReason.legacy,
            ),
          ],
        ),
      );
      inFolder('$copy-twin').writeAsStringSync('x');

      await delete(copy);
      expect(keys.deleted, isEmpty);
      await delete(entry.file);
      expect(keys.deleted, isEmpty);
      await delete('$copy-twin');
      expect(keys.deleted, [entry.key]);
      expect(keys.values[now.currentKey], isNotNull);
    });

    test('of a file that is already gone is a no-op', () async {
      await createOneSetAside();
      final recordText = recordFile().readAsStringSync();

      await delete('kitaab.db.set-aside-unknown');

      expect(recordFile().readAsStringSync(), recordText);
      expect(keys.deleted, isEmpty);
    });

    test('killed between any two steps, the file is listed until its own '
        'file is gone, and the next delete finishes the job', () async {
      late SetAsideDatabase entry;
      await killAtEveryStep(
        arrange: () async {
          await createOneSetAside();
          entry = record()!.setAside.single;
        },
        action: (hook) => delete(entry.file, hook: hook),
        check: (killAt) async {
          expect(await openAndProbe(), 'second', reason: 'step $killAt');
          final listed = await list();
          if (listed.isNotEmpty) {
            expect(listed.single.file, entry.file, reason: 'step $killAt');
            await delete(entry.file);
          } else {
            // Gone from the list: any other delete finishes it.
            await delete('kitaab.db.set-aside-unknown');
          }
          expect(record()!.setAside, isEmpty, reason: 'step $killAt');
          expect(keys.values.containsKey(entry.key), isFalse);
          expect(
            folderNames().where((name) => name.startsWith(entry.file)),
            isEmpty,
            reason: 'step $killAt',
          );
        },
      );
    });
  });
}

final class _Killed implements Exception {
  const new(this.step);

  final DatabaseStep step;
}
