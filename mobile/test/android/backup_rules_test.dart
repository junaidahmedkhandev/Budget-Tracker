import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/encrypted_database.dart';

/// The Android backup rules exclude exactly what the code writes
/// (ADR-0002): the database folder and flutter_secure_storage's two
/// SharedPreferences files. The Android build itself is checked in CI.
void main() {
  const res = 'android/app/src/main/res/xml';
  final expected = [
    '<exclude domain="file" path="$databaseFolderName" />',
    '<exclude domain="sharedpref" path="FlutterSecureStorage.xml" />',
    '<exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml" />',
  ];

  test('cloud backup and device transfer (API 31+) exclude the database '
      'and its key', () {
    final rules = File('$res/data_extraction_rules.xml').readAsStringSync();
    for (final section in ['cloud-backup', 'device-transfer']) {
      final from = rules.indexOf('<$section>');
      final to = rules.indexOf('</$section>');
      expect(from, greaterThanOrEqualTo(0), reason: section);
      final body = rules.substring(from, to);
      for (final line in expected) {
        expect(body, contains(line), reason: '$section: $line');
      }
    }
  });

  test('Auto Backup on API 24-30 excludes them too', () {
    final rules = File('$res/backup_rules.xml').readAsStringSync();
    for (final line in expected) {
      expect(rules, contains(line));
    }
  });

  test('the manifest uses both rule files', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
  });
}
